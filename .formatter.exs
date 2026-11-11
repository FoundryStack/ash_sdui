[
  import_deps: [:ash, :spark, :phoenix],
  plugins: [Phoenix.LiveView.HTMLFormatter],
  inputs: [
    "*.exs",
    "{config,lib,test}/**/*.{ex,exs}",
    "examples/*/*.exs",
    "examples/*/{config,lib,test}/**/*.{ex,exs}"
  ]
]
