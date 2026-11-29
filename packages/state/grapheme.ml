let find_cluster_break text ?forward ?include_extending pos =
  Codemirror_unicode.Grapheme.find_cluster_break ?forward ?include_extending text pos
