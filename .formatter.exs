[
  inputs: ["mix.exs", "{config,laws,lib,test,mix}/**/*.{ex,exs}"],
  # Lynx's macros, copied from its exported `locals_without_parens`:
  # `import_deps: [:lynx]` would fail outside the `:laws` environment,
  # the only one that declares Lynx.
  locals_without_parens: [
    docp: 1,
    law: 2,
    laws: 2,
    server_law: 2,
    termination_suffix: 2,
    termination_suffix: 3,
    dynamic: 1,
    cutoff: 1,
    cutoff_impls: 1,
    cutoff_impls: 2,
    prelude: 1,
    postlude: 1
  ],
  line_length: 100
]
