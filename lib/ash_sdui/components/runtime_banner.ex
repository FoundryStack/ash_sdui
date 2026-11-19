defmodule AshSDUI.Components.RuntimeBanner do
  @moduledoc """
  Surfaces runtime state that is not part of the record itself: in-flight
  optimistic updates, offline mode, and the last error. Error reasons that
  are not strings show as a plain message, never as raw terms.

  Extracted from the `AshSDUI.LiveResource` renderer so that the tree path renders it
  too, and so hosts can override or skip it like any other node.
  """

  use Phoenix.Component
  alias AshSDUI.I18n

  alias AshSDUI.Runtime.State

  def __ash_sdui_component_name__, do: "AshSDUI.RuntimeBanner@v1"
  def __ash_sdui_fragment__, do: ""
  def __ash_sdui_subject_types__, do: []

  attr(:state, :any, default: nil)
  attr(:class, :string, default: nil)

  def render(assigns) do
    assigns =
      assigns
      |> assign(:pending_count, State.pending_count(assigns[:state]))
      |> assign(:offline?, State.offline?(assigns[:state]))
      |> assign(:last_error, State.last_error(assigns[:state]))

    ~H"""
    <div
      :if={@pending_count > 0 || @offline? || @last_error}
      class={["space-y-2", @class]}
      data-testid="runtime-banner"
    >
      <div :if={@pending_count > 0} class="alert alert-info py-2 text-sm">
        <span>{pending_message(@pending_count)}</span>
      </div>

      <div :if={@offline?} class="alert alert-warning py-2 text-sm">
        <span>{I18n.t("Working offline. Showing the last known state.")}</span>
      </div>

      <div :if={@last_error} class="alert alert-error py-2 text-sm">
        <span>{error_message(@last_error)}</span>
      </div>
    </div>
    """
  end

  defp pending_message(count),
    do: I18n.tn("%{count} update is syncing.", "%{count} updates are syncing.", count)

  defp error_message(%{reason: reason}) when is_binary(reason), do: reason
  defp error_message(%{reason: :validation_error}), do: "Not saved. Check the highlighted fields."
  defp error_message(_error), do: "Something went wrong. Try again."
end
