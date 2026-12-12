defmodule AshSDUI.OptimisticLock do
  @moduledoc """
  Optimistic locking for generated forms and action dialogs.

  A view declares `optimistic_lock: :version` or
  `optimistic_lock: [version: :version, by: :updated_by, at: :updated_at]`.
  On submit the update is filtered on the version the form was opened with
  and bumps it, unless the action already changes it (for example with
  Ash's `optimistic_lock/1`). A submit against a newer stored version fails
  with a plain message naming who changed the record and when, when the
  `by` and `at` attributes are declared. The message is a template with
  `%{by}` and `%{at}` vars, so a host translator can localise it.
  """

  alias Ash.Error.Changes.InvalidChanges

  @type t :: %{version: atom, by: atom | nil, at: atom | nil}

  @spec config(atom | keyword | nil) :: t | nil
  def config(nil), do: nil
  def config(version) when is_atom(version), do: %{version: version, by: nil, at: nil}

  def config(opts) when is_list(opts),
    do: %{version: Keyword.fetch!(opts, :version), by: opts[:by], at: opts[:at]}

  @doc "Applies the lock to an update changeset; other changesets pass through."
  def prepare(changeset, nil), do: changeset

  def prepare(%Ash.Changeset{action_type: :update} = changeset, %{version: version} = lock) do
    case Map.get(changeset.data, version) do
      nil ->
        changeset

      current ->
        changeset
        |> Ash.Changeset.filter([{version, current}])
        |> bump(version, current)
        |> Ash.Changeset.before_action(&check(&1, lock, current))
    end
  end

  def prepare(changeset, _lock), do: changeset

  @doc "The stale-record error for a stored record, with `by` and `at` when declared."
  def stale_error(stored, lock) do
    by = lock.by && Map.get(stored, lock.by)
    at = lock.at && Map.get(stored, lock.at)

    {message, vars} =
      case {by, at} do
        {nil, nil} -> {"Changed by someone else: reload the form", []}
        {by, nil} -> {"Changed by %{by}: reload the form", [by: by]}
        {nil, at} -> {"Changed at %{at}: reload the form", [at: format_time(at)]}
        {by, at} -> {"Changed by %{by} at %{at}: reload the form", [by: by, at: format_time(at)]}
      end

    InvalidChanges.exception(message: message, vars: vars)
  end

  defp bump(changeset, version, current) do
    if Ash.Changeset.changing_attribute?(changeset, version),
      do: changeset,
      else: Ash.Changeset.force_change_attribute(changeset, version, current + 1)
  end

  defp check(changeset, lock, current) do
    case stored(changeset) do
      {:ok, stored} ->
        if Map.get(stored, lock.version) == current,
          do: changeset,
          else: Ash.Changeset.add_error(changeset, stale_error(stored, lock))

      _missing ->
        changeset
    end
  end

  defp stored(changeset) do
    keys = Ash.Resource.Info.primary_key(changeset.resource)

    Ash.get(changeset.resource, Map.take(changeset.data, keys),
      domain: changeset.domain,
      tenant: changeset.tenant,
      authorize?: false
    )
  end

  defp format_time(%DateTime{} = at), do: Calendar.strftime(at, "%Y-%m-%d %H:%M")
  defp format_time(%NaiveDateTime{} = at), do: Calendar.strftime(at, "%Y-%m-%d %H:%M")
  defp format_time(at), do: to_string(at)
end
