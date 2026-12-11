# Hermetic: nothing is started. The kit and core are loaded so registry
# discovery sees their modules, then the registry is built once.
Application.ensure_all_started(:telemetry)
Logger.configure(level: :warning)

for app <- [:ash_sdui, :ash_sdui_daisyui], do: Application.load(app)
AshSDUI.Registry.discover_components()

ExUnit.start()
