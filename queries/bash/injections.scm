; extends

; awk '<program>': highlight the single-quoted program as AWK. Double-quoted
; arguments, such as -v values, stay bash.
((command
  name: (command_name) @_command
  argument: (raw_string) @injection.content)
  (#any-of? @_command "awk" "gawk" "mawk" "nawk")
  (#offset! @injection.content 0 1 0 -1)
  (#set! injection.language "awk"))
