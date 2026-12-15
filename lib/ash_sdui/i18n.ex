defmodule AshSDUI.I18n do
  @moduledoc """
  Translates AshSDUI's built-in user-facing strings.

  Configure a Gettext backend with `config :ash_sdui, :gettext, MyAppWeb.Gettext`.
  Built-in strings use the `"ash_sdui"` domain; copy `priv/gettext/ash_sdui.pot`
  into the host's gettext directory to translate them. Without a backend the
  English msgid is returned with its bindings interpolated.
  """

  @compile {:no_warn_undefined, Gettext}

  @domain "ash_sdui"

  @doc "The configured Gettext backend, or nil."
  @spec backend() :: module | nil
  def backend, do: Application.get_env(:ash_sdui, :gettext)

  @spec t(String.t(), map | keyword) :: String.t()
  def t(msgid, bindings \\ %{}), do: dgettext(backend(), @domain, msgid, bindings)

  @doc """
  Translates application text given as data (titles and descriptions in `screens:` and
  `areas:` of `AshSDUI.Routes.ash_sdui_routes/2`) with the configured backend in the
  `"default"` domain. `nil` stays `nil`.
  """
  @spec app(String.t() | nil) :: String.t() | nil
  def app(nil), do: nil
  def app(msgid), do: dgettext(nil, "default", msgid)

  @spec tn(String.t(), String.t(), non_neg_integer, map | keyword) :: String.t()
  def tn(msgid, msgid_plural, count, bindings \\ %{}) do
    bindings = Map.put(Map.new(bindings), :count, count)

    if usable?(backend()) do
      Gettext.dngettext(backend(), @domain, msgid, msgid_plural, count, bindings)
    else
      interpolate(if(count == 1, do: msgid, else: msgid_plural), bindings)
    end
  end

  @doc "Translates `msgid` in `domain` with `backend`, falling back to the configured backend."
  @spec dgettext(module | nil, String.t(), String.t(), map | keyword) :: String.t()
  def dgettext(backend, domain, msgid, bindings \\ %{}) do
    bindings = Map.new(bindings)

    case resolve_backend(backend) do
      nil -> interpolate(msgid, bindings)
      backend -> Gettext.dgettext(backend, domain, msgid, bindings)
    end
  end

  @doc "Returns `backend` when it is a loaded Gettext backend, else the configured one, else nil."
  @spec resolve_backend(module | nil) :: module | nil
  def resolve_backend(backend) do
    cond do
      usable?(backend) -> backend
      usable?(backend()) -> backend()
      true -> nil
    end
  end

  @doc """
  Sets `locale` for this process: globally for every Gettext backend and
  specifically for the configured one, so label backends follow it too.
  """
  @spec put_locale(String.t() | atom | nil) :: :ok
  def put_locale(nil), do: :ok

  def put_locale(locale) do
    if Code.ensure_loaded?(Gettext) do
      Gettext.put_locale(to_string(locale))
      if usable?(backend()), do: Gettext.put_locale(backend(), to_string(locale))
    end

    :ok
  end

  defp usable?(nil), do: false

  defp usable?(backend) do
    Code.ensure_loaded?(Gettext) and Code.ensure_loaded?(backend) and
      function_exported?(backend, :__gettext__, 1)
  end

  defp interpolate(msgid, bindings) do
    Regex.replace(~r/%\{(\w+)\}/, msgid, fn whole, key ->
      case Enum.find(bindings, fn {k, _} -> to_string(k) == key end) do
        {_, value} -> to_string(value)
        nil -> whole
      end
    end)
  end
end
