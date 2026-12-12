defmodule SduiDemoWeb.Presence do
  use Phoenix.Presence, otp_app: :sdui_demo, pubsub_server: SduiDemo.PubSub
end
