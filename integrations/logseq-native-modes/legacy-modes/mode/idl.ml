(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type state = unit

let builtins =
  String.split_on_char ' '
    "a_correlate abs acos adapt_hist_equal alog alog2 alog10 amoeba annotate \
     app_user_dir app_user_dir_query arg_present array_equal array_indices \
     arrow ascii_template asin assoc atan axis axis bandpass_filter \
     bandreject_filter barplot bar_plot beseli beselj beselk besely beta \
     biginteger bilinear bin_date binary_template bindgen binomial bit_ffs \
     bit_population blas_axpy blk_con boolarr boolean boxplot box_cursor \
     breakpoint broyden bubbleplot butterworth bytarr byte byteorder bytscl \
     c_correlate calendar caldat call_external call_function call_method \
     call_procedure canny catch cd cdf ceil chebyshev check_math chisqr_cvf \
     chisqr_pdf choldc cholsol cindgen cir_3pnt clipboard close clust_wts \
     cluster cluster_tree cmyk_convert code_coverage color_convert \
     color_exchange color_quan color_range_map colorbar colorize_sample \
     colormap_applicable colormap_gradient colormap_rotation colortable comfit \
     command_line_args common compile_opt complex complexarr complexround \
     compute_mesh_normals cond congrid conj constrained_min contour contour \
     convert_coord convol convol_fft coord2to3 copy_lun correlate cos cosh cpu \
     cramer createboxplotdata create_cursor create_struct create_view crossp \
     crvlength ct_luminance cti_test cursor curvefit cv_coord cvttobm \
     cw_animate cw_animate_getp cw_animate_load cw_animate_run cw_arcball \
     cw_bgroup cw_clr_index cw_colorsel cw_defroi cw_field cw_filesel cw_form \
     cw_fslider cw_light_editor cw_light_editor_get cw_light_editor_set \
     cw_orient cw_palette_editor cw_palette_editor_get cw_palette_editor_set \
     cw_pdmenu cw_rgbslider cw_tmpl cw_zoom db_exists dblarr dcindgen dcomplex \
     dcomplexarr define_key define_msgblk define_msgblk_from_file defroi \
     defsysv delvar dendro_plot dendrogram deriv derivsig determ device dfpmin \
     diag_matrix dialog_dbconnect dialog_message dialog_pickfile \
     dialog_printersetup dialog_printjob dialog_read_image dialog_write_image \
     dictionary digital_filter dilate dindgen dissolve dist distance_measure \
     dlm_load dlm_register doc_library double draw_roi edge_dog efont eigenql \
     eigenvec ellipse elmhes emboss empty enable_sysrtn eof eos erase erf erfc \
     erfcx erode errorplot errplot estimator_filter execute exit exp expand \
     expand_path expint extract extract_slice f_cvf f_pdf factorial fft \
     file_basename file_chmod file_copy file_delete file_dirname \
     file_expand_path file_gunzip file_gzip file_info file_lines file_link \
     file_mkdir file_move file_poll_input file_readlink file_same file_search \
     file_tar file_test file_untar file_unzip file_which file_zip filepath \
     findgen finite fix flick float floor flow3 fltarr flush \
     format_axis_values forward_function free_lun fstat fulstr funct function \
     fv_test fx_root fz_roots gamma gamma_ct gauss_cvf gauss_pdf gauss_smooth \
     gauss2dfit gaussfit gaussian_function gaussint get_drive_list \
     get_dxf_objects get_kbrd get_login_info get_lun get_screen_size getenv \
     getwindows greg2jul grib grid_input grid_tps grid3 griddata gs_iter \
     h_eq_ct h_eq_int hanning hash hdf hdf5 heap_free heap_gc heap_nosave \
     heap_refcount heap_save help hilbert hist_2d hist_equal histogram hls \
     hough hqr hsv i18n_multibytetoutf8 i18n_multibytetowidechar \
     i18n_utf8tomultibyte i18n_widechartomultibyte ibeta icontour \
     iconvertcoord idelete identity idl_base64 idl_container idl_validname \
     idlexbr_assistant idlitsys_createtool idlunit iellipse igamma igetcurrent \
     igetdata igetid igetproperty iimage image image_cont image_statistics \
     image_threshold imaginary imap indgen int_2d int_3d int_tabulated intarr \
     interpol interpolate interval_volume invert ioctl iopen ir_filter iplot \
     ipolygon ipolyline iputdata iregister ireset iresolve irotate isa isave \
     iscale isetcurrent isetproperty ishft isocontour isosurface isurface \
     itext itranslate ivector ivolume izoom journal json_parse json_serialize \
     jul2greg julday keyword_set krig2d kurtosis kw_test l64indgen la_choldc \
     la_cholmprove la_cholsol la_determ la_eigenproblem la_eigenql la_eigenvec \
     la_elmhes la_gm_linear_model la_hqr la_invert la_least_square_equality \
     la_least_squares la_linear_equation la_ludc la_lumprove la_lusol la_svd \
     la_tridc la_trimprove la_triql la_trired la_trisol label_date \
     label_region ladfit laguerre lambda lambdap lambertw laplacian \
     least_squares_filter leefilt legend legendre linbcg lindgen linfit \
     linkimage list ll_arc_distance lmfit lmgr lngamma lnp_test loadct \
     locale_get logical_and logical_or logical_true lon64arr lonarr long \
     long64 lsode lu_complex ludc lumprove lusol m_correlate machar make_array \
     make_dll make_rt map mapcontinents mapgrid map_2points map_continents \
     map_grid map_image map_patch map_proj_forward map_proj_image \
     map_proj_info map_proj_init map_proj_inverse map_set matrix_multiply \
     matrix_power max md_test mean meanabsdev mean_filter median memory \
     mesh_clip mesh_decimate mesh_issolid mesh_merge mesh_numtriangles \
     mesh_obj mesh_smooth mesh_surfacearea mesh_validate mesh_volume message \
     min min_curve_surf mk_html_help modifyct moment morph_close \
     morph_distance morph_gradient morph_hitormiss morph_open morph_thin \
     morph_tophat multi n_elements n_params n_tags ncdf newton noise_hurl \
     noise_pick noise_scatter noise_slur norm obj_class obj_destroy \
     obj_hasmethod obj_isa obj_new obj_valid objarr on_error on_ioerror \
     online_help openr openu openw oplot oploterr orderedhash p_correlate \
     parse_url particle_trace path_cache path_sep pcomp plot plot3d plot \
     plot_3dbox plot_field ploterr plots polar_contour polar_surface polyfill \
     polyshade pnt_line point_lun polarplot poly poly_2d poly_area poly_fit \
     polyfillv polygon polyline polywarp popd powell pref_commit pref_get \
     pref_set prewitt primes print printf printd pro product profile profiler \
     profiles project_vol ps_show_fonts psafm pseudo ptr_free ptr_new \
     ptr_valid ptrarr pushd qgrid3 qhull qromb qromo qsimp query_* query_ascii \
     query_bmp query_csv query_dicom query_gif query_image query_jpeg \
     query_jpeg2000 query_mrsid query_pict query_png query_ppm query_srf \
     query_tiff query_video query_wav r_correlate r_test radon randomn randomu \
     ranks rdpix read readf read_ascii read_binary read_bmp read_csv \
     read_dicom read_gif read_image read_interfile read_jpeg read_jpeg2000 \
     read_mrsid read_pict read_png read_ppm read_spr read_srf read_sylk \
     read_tiff read_video read_wav read_wave read_x11_bitmap read_xwd reads \
     readu real_part rebin recall_commands recon3 reduce_colors reform \
     region_grow register_cursor regress replicate replicate_inplace \
     resolve_all resolve_routine restore retall return reverse rk4 roberts rot \
     rotate round routine_filepath routine_info rs_test s_test save savgol \
     scale3 scale3d scatterplot scatterplot3d scope_level scope_traceback \
     scope_varfetch scope_varname search2d search3d sem_create sem_delete \
     sem_lock sem_release set_plot set_shading setenv sfit shade_surf \
     shade_surf_irr shade_volume shift shift_diff shmdebug shmmap shmunmap \
     shmvar show3 showfont signum simplex sin sindgen sinh size skewness \
     skip_lun slicer3 slide_image smooth sobel socket sort spawn sph_4pnt \
     sph_scat spher_harm spl_init spl_interp spline spline_p sprsab sprsax \
     sprsin sprstp sqrt standardize stddev stop strarr strcmp strcompress \
     streamline streamline stregex stretch string strjoin strlen strlowcase \
     strmatch strmessage strmid strpos strput strsplit strtrim struct_assign \
     struct_hide strupcase surface surface surfr svdc svdfit svsol swap_endian \
     swap_endian_inplace symbol systime t_cvf t_pdf t3d tag_names tan tanh \
     tek_color temporary terminal_size tetra_clip tetra_surface tetra_volume \
     text thin thread threed tic time_test2 timegen timer timestamp \
     timestamptovalues tm_test toc total trace transpose tri_surf triangulate \
     trigrid triql trired trisol truncate_lun ts_coef ts_diff ts_fcast \
     ts_smooth tv tvcrs tvlct tvrd tvscl typename uindgen uint uintarr \
     ul64indgen ulindgen ulon64arr ulonarr ulong ulong64 uniq unsharp_mask \
     usersym value_locate variance vector vector_field vel velovect vert_t3d \
     voigt volume voronoi voxel_proj wait warp_tri watershed wdelete wf_draw \
     where widget_base widget_button widget_combobox widget_control \
     widget_displaycontextmenu widget_draw widget_droplist widget_event \
     widget_info widget_label widget_list widget_propertysheet widget_slider \
     widget_tab widget_table widget_text widget_tree widget_tree_move \
     widget_window wiener_filter window window write_bmp write_csv write_gif \
     write_image write_jpeg write_jpeg2000 write_nrif write_pict write_png \
     write_ppm write_spr write_srf write_sylk write_tiff write_video write_wav \
     write_wave writeu wset wshow wtn wv_applet wv_cwt wv_cw_wavelet \
     wv_denoise wv_dwt wv_fn_coiflet wv_fn_daubechies wv_fn_gaussian \
     wv_fn_haar wv_fn_morlet wv_fn_paul wv_fn_symlet wv_import_data \
     wv_import_wavelet wv_plot3d_wps wv_plot_multires wv_pwt wv_tool_denoise \
     xbm_edit xdisplayfile xdxf xfont xinteranimate xloadct xmanager xmng_tmpl \
     xmtool xobjview xobjview_rotate xobjview_write_image xpalette xpcolor \
     xplot3d xregistered xroi xsq_test xsurface xvaredit xvolume \
     xvolume_rotate xvolume_write_image xyouts zlib_compress zlib_uncompress \
     zoom zoom_24"

let keywords =
  String.split_on_char ' '
    "begin end endcase endfor endwhile endif endrep endforeach break case \
     continue for foreach goto if then else repeat until switch while do pro \
     function"

let words =
  let table = Hashtbl.create (List.length builtins + List.length keywords) in
  List.iter (fun word -> Hashtbl.replace table word "builtin") builtins;
  List.iter (fun word -> Hashtbl.replace table word "keyword") keywords;
  table

let max_word_length =
  Hashtbl.fold (fun word _ length -> max length (String.length word)) words 0

let at line pos = if pos < Text.length line then Text.get line pos else -1

let rec skip line pos test =
  if test (at line pos) then skip line (pos + 1) test else pos

let digit n = n >= 0x30 && n <= 0x39
let hex_digit n = digit n || (n >= 0x41 && n <= 0x46) || (n >= 0x61 && n <= 0x66)
let ascii_letter n = (n >= 0x41 && n <= 0x5a) || (n >= 0x61 && n <= 0x7a)
let ascii_word n = ascii_letter n || digit n || n = 0x5f
let identifier_start n = ascii_letter n || n = 0x5f || n >= 0xa1
let identifier_continue n = identifier_start n || digit n

let after_sign line pos =
  match at line pos with 0x2b | 0x2d -> pos + 1 | _ -> pos

let exponent_end line pos =
  match at line pos with
  | 0x44 | 0x45 | 0x64 | 0x65 ->
      let first = after_sign line (pos + 1) in
      let last = skip line first digit in
      if last > first then last else pos
  | _ -> pos

let number_end line start =
  let first = after_sign line start in
  if
    at line first = 0x30
    && at line (first + 1) = 0x78
    && hex_digit (at line (first + 2))
  then skip line (first + 3) hex_digit
  else
    let last = skip line first digit in
    if at line last = 0x2e && digit (at line (last + 1)) then
      exponent_end line (skip line (last + 2) digit)
    else if last > first then exponent_end line last
    else start

let quoted_end line start quote =
  let rec scan pos fallback =
    let ch = at line pos in
    if ch < 0 then fallback
    else if ch <> quote then scan (pos + 1) fallback
    else if at line (pos + 1) = quote then
      (* Prefer an escaped pair, but the first quote can also close the token. *)
      scan (pos + 2) (pos + 1)
    else pos + 1
  in
  scan (start + 1) start

let lower_at line pos = Char.lowercase_ascii (Char.chr (Text.get line pos))

let word_style line start stop =
  let length = stop - start in
  let known =
    if length > 0 && length <= max_word_length then
      Hashtbl.find_opt words
        (String.init length (fun i -> lower_at line (start + i)))
    else None
  in
  match known with
  | Some _ -> known
  | None ->
      (* In the pinned regexp "query_*" matches "query" and any number of
         underscores. The ASCII word scan supplies its trailing word boundary. *)
      if
        length >= 5
        && lower_at line start = 'q'
        && lower_at line (start + 1) = 'u'
        && lower_at line (start + 2) = 'e'
        && lower_at line (start + 3) = 'r'
        && lower_at line (start + 4) = 'y'
        && skip line (start + 5) (( = ) 0x5f) = stop
      then Some "builtin"
      else None

let token stream () =
  if Stream.eat_space stream then None
  else
    let line = Stream.string stream and start = Stream.pos stream in
    let finish stop style =
      Stream.set_pos stream stop;
      style
    in
    let ch = at line start in
    match ch with
    | -1 -> None
    | 0x3b ->
        Stream.skip_to_end stream;
        Some "comment"
    | 0x22 | 0x27 ->
        let stop = quoted_end line start ch in
        if stop > start then finish stop (Some "string")
        else finish (start + 1) None
    | _ ->
        let number =
          if digit ch || ch = 0x2e || ch = 0x2b || ch = 0x2d then
            number_end line start
          else start
        in
        if number > start then finish number (Some "number")
        else if identifier_start ch then
          let boundary =
            if ascii_word ch then skip line (start + 1) ascii_word else start
          in
          match word_style line start boundary with
          | Some _ as style -> finish boundary style
          | None ->
              (* Alphabetic boolean operators are consumed by this identifier rule. *)
              finish
                (skip line (max (start + 1) boundary) identifier_continue)
                (Some "variable")
        else
          let style =
            match ch with
            | 0x2b | 0x2d | 0x2a | 0x26 | 0x3d | 0x3c | 0x3e | 0x2f | 0x40
            | 0x23 | 0x7e | 0x24 ->
                Some "operator"
            | _ -> None
          in
          finish (start + 1) style

let idl =
  Mode.Parser.create ~name:"idl"
    ~language_data:(Mode.data ~autocomplete:(builtins @ keywords) [])
    ~start_state:(fun _ -> ())
    ~copy_state:Fun.id token
