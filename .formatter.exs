[
  import_deps: [:ash, :spark, :phoenix, :phoenix_live_view],
  plugins: [Phoenix.LiveView.HTMLFormatter],
  inputs: [
    "*.exs",
    "{config,lib,test}/**/*.{ex,exs}",
    "examples/*/*.exs",
    "examples/*/{config,lib,test}/**/*.{ex,exs}"
  ],
  subdirectories: ["ash_sdui_daisyui"]
]
