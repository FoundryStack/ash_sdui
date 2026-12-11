defmodule AshSDUIDaisyUI.ThemeTest do
  # Theme only through daisyUI CSS variables: kit source must not carry
  # literal colors, so an app restyles by its theme, never by forking.
  use ExUnit.Case, async: true

  @palette ~w(slate gray zinc stone red orange amber yellow lime green emerald teal cyan sky blue
              indigo violet purple fuchsia pink rose)

  @literal_colors [
    ~r/(?<![\w&{])#[0-9a-fA-F]{3}(?:[0-9a-fA-F]{3})?(?:[0-9a-fA-F]{2})?\b/,
    ~r/\b(?:rgba?|hsla?|oklch|oklab|lab|lch)\(/,
    ~r/\b(?:bg|text|border|ring|fill|stroke|outline|from|via|to|divide|decoration|caret|accent|shadow)-(?:#{Enum.join(@palette, "|")}|neutral)-\d{2,3}\b/,
    ~r/\b(?:bg|text|border|ring|fill|stroke)-(?:white|black)\b/
  ]

  test "kit source uses only daisyUI semantic colors" do
    files = Path.wildcard(Path.expand("../lib/**/*.ex", __DIR__))
    assert files != []

    offenders =
      for file <- files,
          {line, number} <- file |> File.read!() |> String.split("\n") |> Enum.with_index(1),
          Enum.any?(@literal_colors, &Regex.match?(&1, line)),
          do: "#{Path.relative_to_cwd(file)}:#{number}: #{String.trim(line)}"

    assert offenders == []
  end

  test "inline styles only set daisyUI component variables or a background image" do
    files = Path.wildcard(Path.expand("../lib/**/*.ex", __DIR__))

    offenders =
      for file <- files,
          {line, number} <- file |> File.read!() |> String.split("\n") |> Enum.with_index(1),
          line =~ "style={",
          not (line =~ ~s(style={"--value:) or line =~ "background-image"),
          do: "#{Path.relative_to_cwd(file)}:#{number}"

    assert offenders == []
  end
end
