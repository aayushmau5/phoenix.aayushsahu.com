defmodule Accumulator.Blogs do
  @moduledoc "Private Markdown drafts shared by the signed-in dashboard and TUI."
  import Ecto.Query
  alias Accumulator.Repo

  defmodule Draft do
    use Ecto.Schema

    @primary_key {:id, :binary_id, autogenerate: false}
    schema "blog_drafts" do
      field(:title, :string)
      field(:body, :string)
      field(:revision, :integer)
      timestamps(type: :utc_datetime_usec)
    end
  end

  @topic "private:blog_drafts"

  def subscribe, do: Phoenix.PubSub.subscribe(Accumulator.PubSub, @topic)

  def list do
    Repo.all(
      from(d in Draft,
        order_by: [desc: d.updated_at],
        select: map(d, [:id, :title, :revision, :updated_at])
      )
    )
  end

  def get(id) do
    with {:ok, id} <- uuid(id), %Draft{} = draft <- Repo.get(Draft, id) do
      snapshot(draft)
    else
      _ -> nil
    end
  end

  def create(title \\ "", body \\ "") do
    save(%{"id" => Ecto.UUID.generate(), "revision" => 0, "title" => title, "body" => body})
  end

  # Revision zero is create-only. A retry after a dropped reply cannot duplicate a draft.
  def save(%{"id" => id, "title" => title, "body" => body, "revision" => rev})
      when is_binary(title) and is_binary(body) and is_integer(rev) and rev >= 0 and
             rev < 9_007_199_254_740_991 do
    with {:ok, id} <- uuid(id),
         false <- String.contains?(title, <<0>>) or String.contains?(body, <<0>>) do
      attrs = %{title: title, body: body, updated_at: DateTime.utc_now(), revision: rev + 1}

      case write(id, rev, attrs) do
        {1, [draft]} ->
          data = snapshot(draft)
          Phoenix.PubSub.broadcast_from(Accumulator.PubSub, self(), @topic, {:blog_saved, data})
          {:ok, data}

        {0, _} ->
          if current = get(id), do: {:conflict, current}, else: :error
      end
    else
      _ -> :error
    end
  end

  def save(_), do: :error

  defp write(id, 0, attrs) do
    row = Map.merge(attrs, %{id: id, inserted_at: attrs.updated_at})
    Repo.insert_all(Draft, [row], on_conflict: :nothing, returning: true)
  end

  defp write(id, rev, attrs) do
    query = from(d in Draft, where: d.id == ^id and d.revision == ^rev, select: d)
    Repo.update_all(query, set: Map.to_list(attrs))
  end

  defp uuid(id) when is_binary(id) and byte_size(id) == 36, do: Ecto.UUID.cast(id)
  defp uuid(_), do: :error
  defp snapshot(draft), do: Map.take(draft, [:id, :revision, :title, :body])
end
