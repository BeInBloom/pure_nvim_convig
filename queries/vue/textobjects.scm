;; extends

[
  (element)
  (template_element)
  (script_element)
  (style_element)
] @tag.outer

(element
  (start_tag)
  .
  (_) @tag.inner
  .
  (end_tag))

(element
  (start_tag)
  _+ @tag.inner
  (end_tag))

(template_element
  (start_tag)
  .
  (_) @tag.inner
  .
  (end_tag))

(template_element
  (start_tag)
  _+ @tag.inner
  (end_tag))

(script_element
  (start_tag)
  .
  (_) @tag.inner
  .
  (end_tag))

(script_element
  (start_tag)
  _+ @tag.inner
  (end_tag))

(style_element
  (start_tag)
  .
  (_) @tag.inner
  .
  (end_tag))

(style_element
  (start_tag)
  _+ @tag.inner
  (end_tag))
