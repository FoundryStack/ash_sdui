# Fixtures for the controls that work without scripts (test/ash_sdui/native_controls_test.exs).

defmodule AshSDUI.TestFixtures.Native.Domain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(AshSDUI.TestFixtures.Native.Note)
  end
end

defmodule AshSDUI.TestFixtures.Native.Note do
  @moduledoc false
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.Native.Domain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  ets do
    private?(false)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, allow_nil?: false, public?: true)
    attribute(:body, :string, public?: true)
    attribute(:archived, :boolean, allow_nil?: false, default: false, public?: true)
  end

  actions do
    defaults([:read, create: [:title, :body], update: [:title, :body]])

    update :archive do
      accept([])
      change(set_attribute(:archived, true))
    end
  end

  policies do
    policy action(:archive) do
      forbid_if(expr(title == "Locked"))
      authorize_if(actor_present())
    end

    policy always() do
      authorize_if(actor_present())
    end
  end
end

defmodule AshSDUI.TestFixtures.Native.ConfirmUI do
  @moduledoc false
  use AshSDUI.Resource.Standalone

  sdui do
    for_resource(AshSDUI.TestFixtures.Native.Note)

    ui_intent(:archive,
      label: "Mark for deletion",
      placement: :row,
      target: {:ash_action, :archive},
      confirm: "Mark this note for deletion?"
    )
  end
end

defmodule AshSDUI.TestFixtures.Native.NoteCard do
  @moduledoc false
  # A note card drawn by an application component with its own form, which posts its own
  # event without scripts (`AshSDUI.NativeEvents`).
  use Phoenix.Component
  @behaviour AshSDUI.NativeEvents

  alias AshSDUI.Components.Native
  alias AshSDUI.TestFixtures.Native.Domain

  def card(assigns) do
    assigns =
      assigns
      |> assign(:url, Native.url(assigns.ash_sdui_uri))
      |> assign(:rename, Map.get(assigns, :rename, %{}))

    ~H"""
    <h1 id="note-title">{@subject.title}</h1>
    <form id="note-rename" action={@url} method="post" phx-submit="rename">
      <Native.fields url={@url} event="rename" />
      <input type="text" name="rename[title]" value={@rename[:title] || @subject.title} />
      <p :if={@rename[:error]} role="alert">{@rename[:error]}</p>
    </form>
    """
  end

  @impl AshSDUI.NativeEvents
  def native_events, do: ~w(rename)

  @impl AshSDUI.NativeEvents
  def handle_native_event("rename", %{"rename" => %{"title" => title}}, socket) do
    context = socket.assigns.ash_sdui_context

    case Ash.update(socket.assigns.subject, %{title: title},
           actor: context.actor,
           tenant: context.tenant,
           domain: Domain
         ) do
      {:ok, _note} ->
        {:noreply, Phoenix.LiveView.put_flash(socket, :info, "Renamed")}

      {:error, _error} ->
        {:invalid, assign(socket, :rename, %{title: title, error: "The title is required"})}
    end
  end
end
