defmodule AshSDUI.TestGettext do
  @moduledoc false
  use Gettext.Backend, otp_app: :ash_sdui
end

defmodule AshSDUI.TestLabelGettext do
  @moduledoc false
  use Gettext.Backend, otp_app: :ash_sdui, priv: "test/support/gettext"
end
