#include <limits.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include <caml/alloc.h>
#include <caml/bigarray.h>
#include <caml/custom.h>
#include <caml/fail.h>
#include <caml/memory.h>
#include <caml/mlvalues.h>

#include "cutils.h"
#include "libregexp.h"

/* libregexp calls these hooks without a JavaScript context. */
int lre_check_stack_overflow(void *opaque, size_t alloca_size)
{
    uintptr_t origin = *(const uintptr_t *)opaque;
    uintptr_t here = (uintptr_t)&origin;
    size_t used = origin > here ? origin - here : here - origin;
    const size_t limit = 128 * 1024;
    return used >= limit || alloca_size >= limit - used;
}

int lre_check_timeout(void *opaque)
{
    (void)opaque;
    return 0;
}

void *lre_realloc(void *opaque, void *ptr, size_t size)
{
    (void)opaque;
    if (size == 0) {
        free(ptr);
        return NULL;
    }
    return realloc(ptr, size);
}

#define Bytecode_val(v) (*((uint8_t **)Data_custom_val(v)))

static void finalize_bytecode(value bytecode)
{
    free(Bytecode_val(bytecode));
}

static struct custom_operations bytecode_ops = {
    "codemirror-ml.regexp.bytecode",
    finalize_bytecode,
    custom_compare_default,
    custom_hash_default,
    custom_serialize_default,
    custom_deserialize_default,
    custom_compare_ext_default,
    custom_fixed_length_default
};

static struct custom_operations capture_scratch_ops = {
    "codemirror-ml.regexp.capture_scratch",
    custom_finalize_default,
    custom_compare_default,
    custom_hash_default,
    custom_serialize_default,
    custom_deserialize_default,
    custom_compare_ext_default,
    custom_fixed_length_default
};

static int compile_flags(value flags)
{
    int result = 0;
    for (mlsize_t i = 0; i < caml_string_length(flags); ++i) {
        switch (Byte_u(flags, i)) {
        case 'd': result |= LRE_FLAG_INDICES; break;
        case 'g': result |= LRE_FLAG_GLOBAL; break;
        case 'i': result |= LRE_FLAG_IGNORECASE; break;
        case 'm': result |= LRE_FLAG_MULTILINE; break;
        case 's': result |= LRE_FLAG_DOTALL; break;
        case 'u': result |= LRE_FLAG_UNICODE; break;
        case 'v': result |= LRE_FLAG_UNICODE_SETS; break;
        case 'y': result |= LRE_FLAG_STICKY; break;
        }
    }
    return result;
}

static value compile_error(const char *message)
{
    CAMLparam0();
    CAMLlocal2(result, text);
    text = caml_copy_string(message);
    result = caml_alloc_small(1, 1);
    Field(result, 0) = text;
    CAMLreturn(result);
}

CAMLprim value cm_regexp_compile(value source, value flags)
{
    CAMLparam2(source, flags);
    CAMLlocal2(bytecode, result);
    mlsize_t length = Wosize_val(source);
    int re_flags = compile_flags(flags);
    int unicode = (re_flags & (LRE_FLAG_UNICODE | LRE_FLAG_UNICODE_SETS)) != 0;
    char error[128];
    int bytecode_length;
    uintptr_t stack_origin = (uintptr_t)&stack_origin;

    if (length > (INT_MAX - 8) / 3)
        CAMLreturn(compile_error("regular expression source is too large"));

    bytecode = caml_alloc_custom_mem(&bytecode_ops, sizeof(uint8_t *),
                                    length * 3 + 512);
    Bytecode_val(bytecode) = NULL;
    /* libregexp takes WTF-8 in Unicode mode and CESU-8 in legacy mode.
       Pad the terminator for the parser's short lookahead. */
    uint8_t *pattern = malloc(length * 3 + 8);
    if (!pattern)
        caml_raise_out_of_memory();
    uint8_t *out = pattern;
    for (mlsize_t pos = 0; pos < length; ++pos) {
        uint32_t code = Int_val(Field(source, pos));
        if (unicode && is_hi_surrogate(code) && pos + 1 < length) {
            uint32_t low = Int_val(Field(source, pos + 1));
            if (is_lo_surrogate(low)) {
                ++pos;
                code = from_surrogate(code, low);
            }
        }
        out += unicode_to_utf8(out, code);
    }
    memset(out, 0, 8);

    Bytecode_val(bytecode) =
        lre_compile(&bytecode_length, error, sizeof(error), (const char *)pattern,
                    (size_t)(out - pattern), re_flags, &stack_origin);
    free(pattern);
    if (!Bytecode_val(bytecode))
        CAMLreturn(compile_error(error));

    result = caml_alloc_small(1, 0);
    Field(result, 0) = bytecode;
    CAMLreturn(result);
}

CAMLprim value cm_regexp_group_names(value bytecode)
{
    CAMLparam1(bytecode);
    CAMLlocal2(result, name);
    const uint8_t *program = Bytecode_val(bytecode);
    const char *names = lre_get_groupnames(program);
    int count = names ? lre_get_capture_count(program) : 0;

    result = caml_alloc(count, 0);
    if (count) {
        name = caml_copy_string("");
        Store_field(result, 0, name);
        for (int i = 1; i < count; ++i) {
            name = caml_copy_string(names);
            Store_field(result, i, name);
            names += strlen(names) + LRE_GROUP_NAME_TRAILER_LEN;
        }
    }
    CAMLreturn(result);
}

CAMLprim value cm_regexp_exec(value bytecode, value input, value from)
{
    CAMLparam3(bytecode, input, from);
    CAMLlocal3(positions, result, scratch);
    const uint8_t *program = Bytecode_val(bytecode);
    intnat length = Caml_ba_array_val(input)->dim[0];
    const uint16_t empty_input = 0;
    const uint8_t *units = length ? Caml_ba_data_val(input)
                                  : (const uint8_t *)&empty_input;
    int alloc_count = lre_get_alloc_count(program);
    uint8_t *small_captures[64];
    uint8_t **captures = small_captures;

    if (length > INT_MAX / 2)
        caml_failwith("regular expression input is too large");
    if (alloc_count > 64) {
        scratch = caml_alloc_custom_mem(&capture_scratch_ops,
                                        alloc_count * sizeof(*captures), 0);
        captures = Data_custom_val(scratch);
    }
    int matched = lre_exec(captures, program, units, Int_val(from), (int)length, 1, NULL);
    if (matched == 0)
        CAMLreturn(Val_int(0));
    if (matched < 0)
        caml_failwith("native regular expression execution failed");

    int slots = 2 * lre_get_capture_count(program);
    positions = caml_alloc(slots, 0);
    if (alloc_count > 64)
        captures = Data_custom_val(scratch);
    for (int i = 0; i < slots; ++i)
        Field(positions, i) = Val_long(captures[i] ? (captures[i] - units) / 2 : -1);
    result = caml_alloc_small(1, 0);
    Field(result, 0) = positions;
    CAMLreturn(result);
}
