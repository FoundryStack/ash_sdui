import Config

# Ash 3.37 requires an explicit choice for how string length is counted. The
# kit's tests define Ash resources, so they need it too; host applications set
# their own.
# https://hexdocs.pm/ash/backwards-compatibility-config.html#default_string_length_count
config :ash, default_string_length_count: :codepoints
