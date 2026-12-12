defmodule AshSduiDaisyui.MixProject do
  use Mix.Project

  def project do
    [
      app: :ash_sdui_daisyui,
      name: "ash_sdui_daisyui",
      version: "0.1.0",
      elixir: "~> 1.18",
      start_permanent: Mix.env() == :prod,
      # Tests define Ash resources, which derive Inspect after consolidation.
      consolidate_protocols: Mix.env() != :test,
      deps: deps(),
      aliases: [test: "test --no-start"],
      description:
        "daisyUI 5 renderer kit for AshSDUI: every daisyUI component as a Phoenix function component and an SDUI node.",
      package: [licenses: ["Apache-2.0"]],
      docs: [main: "readme", extras: ["README.md", "docs/draft.md"]]
    ]
  end

  def application do
    [extra_applications: [:logger]]
  end

  defp deps do
    [
      {:ash_sdui, path: ".."},
      {:phoenix_live_view, "~> 1.0"},
      {:ex_doc, "~> 0.38", only: :dev, runtime: false}
    ]
  end
end
