defmodule Accumulator.Pastes do
  import Ecto.Query
  alias Accumulator.{Pastes.Paste, Repo, Helpers}
  alias PubSubContract.Bus
  alias Accumulator.PubSub.Topics
  alias Accumulator.PubSub.Messages.Paste, as: PasteMsg

  @pubsub Accumulator.PubSub

  def add_paste(changeset) do
    with {:ok, _record} <- Repo.insert(changeset) do
      Bus.publish(@pubsub, PasteMsg.Created.new!([]))
      :ok
    end
  end

  @doc """
  Creates a paste and stores its files.

  `attrs` are the paste params: title, content, time_duration and
  time_type. `uploads` is a list of `%{path, filename, content_type}`.
  The storage directory is created only when there are files, and is
  removed again if the paste cannot be inserted.
  """
  def create_paste_with_files(attrs, uploads) do
    storage_directory = if uploads != [], do: create_storage_dir()
    files = Enum.map(uploads, &store_file(&1, storage_directory))

    changeset =
      %Paste{}
      |> Paste.changeset(attrs)
      |> put_expire_at(DateTime.utc_now())
      |> Ecto.Changeset.put_embed(:files, files)
      |> maybe_put_storage_directory(storage_directory)

    case Repo.insert(changeset) do
      {:ok, paste} ->
        Bus.publish(@pubsub, PasteMsg.Created.new!([]))
        {:ok, paste}

      {:error, changeset} ->
        if storage_directory != nil, do: cleanup_dir(storage_directory)
        {:error, changeset}
    end
  end

  @doc """
  Copies an uploaded file into the storage directory under a sanitized
  name and returns the file's attributes.
  """
  def store_file(%{path: path, filename: filename, content_type: content_type}, storage_directory) do
    sanitized_filename = Zarex.sanitize(filename)
    dest = Path.join([storage_directory, sanitized_filename])
    File.cp!(path, dest)

    %{
      name: sanitized_filename,
      type: content_type,
      storage_path: dest,
      access_path: "/uploads/#{Path.join(Path.basename(storage_directory), sanitized_filename)}"
    }
  end

  @doc """
  Updates a paste's title, content and expiry. The expiry is extended
  from the paste's current expiry by time_duration and time_type, as on
  the edit page.
  """
  def update_paste(%Paste{} = paste, attrs) do
    changeset =
      paste
      |> Paste.update_changeset(attrs)
      |> put_expire_at(paste.expire_at)

    with {:ok, paste} <- Repo.update(changeset) do
      topic = Topics.paste_updates(paste_id: paste.id)
      Bus.publish(@pubsub, PasteMsg.Updated.new!(paste_id: paste.id), topic: topic)
      {:ok, paste}
    end
  end

  @doc """
  Parses an expiry such as `30m`, `12h` or `7d`.
  """
  def parse_expire(value) when is_binary(value) do
    case Regex.run(~r/^([1-9][0-9]*)([mhd])$/, value) do
      [_, duration, unit] -> {:ok, {String.to_integer(duration), expire_unit(unit)}}
      nil -> :error
    end
  end

  def parse_expire(_value), do: :error

  @doc """
  Returns `from` moved forward by the duration, truncated to the second.
  The unit is `:minute`, `:hour` or `:day`, or the same as a string.
  """
  def expiration_time(duration, unit, from \\ DateTime.utc_now()) do
    from
    |> DateTime.add(duration, time_unit!(unit))
    |> DateTime.truncate(:second)
  end

  defp put_expire_at(changeset, from) do
    duration = Ecto.Changeset.get_field(changeset, :time_duration)
    unit = Ecto.Changeset.get_field(changeset, :time_type)

    cond do
      not is_integer(duration) ->
        changeset

      time_unit(unit) == :error ->
        Ecto.Changeset.add_error(changeset, :time_type, "is invalid")

      true ->
        Ecto.Changeset.put_change(changeset, :expire_at, expiration_time(duration, unit, from))
    end
  end

  defp maybe_put_storage_directory(changeset, nil), do: changeset

  defp maybe_put_storage_directory(changeset, storage_directory) do
    Ecto.Changeset.put_change(changeset, :storage_directory, storage_directory)
  end

  defp expire_unit("m"), do: :minute
  defp expire_unit("h"), do: :hour
  defp expire_unit("d"), do: :day

  defp time_unit(unit) when unit in [:minute, :hour, :day], do: unit
  defp time_unit("minute"), do: :minute
  defp time_unit("hour"), do: :hour
  defp time_unit("day"), do: :day
  defp time_unit(_unit), do: :error

  defp time_unit!(unit) do
    case time_unit(unit) do
      :error -> raise ArgumentError, "invalid time unit: #{inspect(unit)}"
      unit -> unit
    end
  end

  def get_all_pastes() do
    current_date_time = DateTime.utc_now() |> DateTime.truncate(:second)

    query =
      from(paste in Paste,
        where: paste.expire_at > ^current_date_time,
        select: paste,
        order_by: [desc: paste.id]
      )

    Repo.all(query)
  end

  def get_paste(id) do
    case Repo.get(Paste, id) do
      nil ->
        nil

      paste ->
        if Helpers.date_passed?(paste.expire_at), do: nil, else: paste
    end
  end

  def delete_paste(id) do
    case Repo.get(Paste, id) do
      nil ->
        nil

      paste ->
        with {:ok, _} <- Repo.delete(paste) do
          if Map.get(paste, :storage_directory) != nil do
            cleanup_dir(paste.storage_directory)
          end

          Bus.publish(@pubsub, PasteMsg.Deleted.new!([]))
          :ok
        end
    end
  end

  def update_existing_paste(changeset) do
    Repo.insert(
      changeset,
      on_conflict: :replace_all,
      conflict_target: [:id]
    )
  end

  def cleanup_expired_pastes() do
    current_date_time = DateTime.utc_now() |> DateTime.truncate(:second)

    get_expired_pastes_dir(current_date_time)
    |> Enum.map(fn dir ->
      if dir != nil, do: cleanup_dir(dir)
    end)

    query =
      from(paste in Paste,
        where: paste.expire_at < ^current_date_time
      )

    Repo.delete_all(query)
    Bus.publish(@pubsub, PasteMsg.Deleted.new!([]))
  end

  def subscribe() do
    Bus.subscribe(@pubsub, PasteMsg.Created.topic())
  end

  def cleanup_files(files) do
    Enum.map(files, &delete_file(&1))
  end

  def create_storage_dir() do
    storage_directory_uuid = Ecto.UUID.generate()

    storage_directory =
      Path.join([Application.fetch_env!(:accumulator, :upload_dir), storage_directory_uuid])

    :ok = File.mkdir(storage_directory)
    storage_directory
  end

  defp get_expired_pastes_dir(current_date_time) do
    query =
      from(paste in Paste,
        where: paste.expire_at < ^current_date_time,
        select: paste.storage_directory
      )

    Repo.all(query)
  end

  defp cleanup_dir(dir) do
    {:ok, _} = File.rm_rf(dir)
  end

  defp delete_file(%{storage_path: path} = _file) do
    File.rm(path)
  end
end
