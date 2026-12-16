defmodule Combat.Matches do
  @moduledoc """
  Matches contains the main public API that the web layer will use to interact
  with the GameServer and therefore also the core Game.
  """

  alias Combat.GameServer
  alias Combat.Game.{Input, State, Arena}

  @alphabet ~c"ABCDEFGHJKMNPQRSTUVWXYZ"

  @max_attempts 5

  @doc """
  Creates a new match and registers as a dynamic supervised process under the
  MatchSupervisor.
  """
  @spec create_match([GameServer.option()]) :: {:ok, String.t()} | {:error, :no_free_id | term()}
  def create_match(opts \\ []) do
    build_match(opts, @max_attempts)
  end

  @doc """
  Looks up a server pid by its ID string.
  """
  @spec whereis(String.t()) :: pid() | nil
  def whereis(id) do
    case Registry.lookup(Combat.MatchRegistry, id) do
      [{pid, _}] -> pid
      [] -> nil
    end
  end

  @doc """
  Returns boolean flag if the given game exists in the registry.
  """
  @spec exists?(String.t()) :: boolean()
  def exists?(id) do
    is_pid(whereis(id))
  end

  @doc """
  Returns a list of all current match ids in the registry.
  """
  @spec list_ids() :: [String.t()]
  def list_ids() do
    Registry.select(Combat.MatchRegistry, [{{:"$1", :_, :_}, [], [:"$1"]}])
  end

  @doc """
  Returns a list of all matches (id and metadata) in the registry.
  """
  @spec list_matches() :: [{String.t(), GameServer.meta()}]
  def list_matches() do
    Registry.select(Combat.MatchRegistry, [
      {{:"$1", :_, :"$2"}, [{:is_map_key, :status, :"$2"}], [{{:"$1", :"$2"}}]}
    ])
  end

  @doc """
  Sets an input onto the specified game. This always returns :ok whether the
  game is found or not, so does nothing if no match with that id is running.
  """
  @spec set_input(String.t(), State.slot(), Input.t()) :: :ok
  def set_input(id, slot, %Input{} = input) do
    GameServer.set_input(GameServer.via(id), slot, input)
  end

  @doc """
  Start the game identified by the id string.
  """
  @spec start_game(String.t()) :: :ok | {:error, :not_found}
  def start_game(id) do
    GameServer.start_game(GameServer.via(id))
  catch
    :exit, {:noproc, _} -> {:error, :not_found}
  end

  @doc """
  Returns a snapshot of the game identified by the given ID.
  """
  @spec snapshot(String.t()) :: {:ok, State.snapshot()} | {:error, :not_found}
  def snapshot(id) do
    {:ok, GameServer.snapshot(GameServer.via(id))}
  catch
    :exit, {:noproc, _} -> {:error, :not_found}
  end

  @doc """
  Returns the arena info of the game identified by the given ID.
  """
  @spec arena_info(String.t()) :: {:ok, Arena.info()} | {:error, :not_found}
  def arena_info(id) do
    {:ok, GameServer.arena_info(GameServer.via(id))}
  catch
    :exit, {:noproc, _} -> {:error, :not_found}
  end

  @doc """
  Stop the given match by id. Returns `{:error, :not_found}` if no match with
  that id is running.
  """
  @spec stop_match(String.t()) :: :ok | {:error, :not_found}
  def stop_match(id) do
    case whereis(id) do
      nil -> {:error, :not_found}
      pid -> DynamicSupervisor.terminate_child(Combat.MatchSupervisor, pid)
    end
  end

  defp build_match(_opts, 0), do: {:error, :no_free_id}

  defp build_match(opts, attempts_left) do
    id = generate_id()
    opts = Keyword.put(opts, :id, id)

    case DynamicSupervisor.start_child(Combat.MatchSupervisor, {GameServer, opts}) do
      {:ok, _pid} ->
        {:ok, id}

      {:error, {:already_started, _pid}} ->
        build_match(Keyword.drop(opts, [:id]), attempts_left - 1)

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp generate_id() do
    for _ <- 1..4, into: "", do: <<Enum.random(@alphabet)>>
  end
end
