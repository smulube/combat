defmodule Combat.GameServer do
  use GenServer, restart: :transient
  require Logger

  alias Combat.Game
  alias Combat.Game.{Arenas, Arena, State, Input}

  @typedoc """
  The permitted options that can be passed to start_link
  """
  @type option() ::
          {:id, String.t()}
          | {:tick_ms, pos_integer()}
          | {:tick_ms, :manual}
          | {:arena, Arena.t()}

  @typedoc false
  @type state() :: %{
          id: String.t(),
          game: State.t(),
          tick_ms: pos_integer() | :manual,
          next_tick_at: integer() | nil,
          dt: float()
        }

  @typedoc """
  Metadata attached to the process in the registry.
  """
  @type meta() :: %{
          created_at: DateTime.t(),
          status: :waiting | :playing | :over
        }

  @default_tick_ms 33

  @spec start_link([option()]) :: GenServer.on_start()
  def start_link(opts) do
    id = Keyword.fetch!(opts, :id)

    GenServer.start_link(__MODULE__, opts,
      name:
        via(id, %{
          created_at: DateTime.utc_now()
        })
    )
  end

  @doc """
  Starts the game if it is waiting, otherwise does nothing.
  """
  @spec start_game(GenServer.server()) :: :ok
  def start_game(server) do
    GenServer.call(server, :start_game)
  end

  @doc """
  Returns a snapshot of the current game state.
  """
  @spec snapshot(GenServer.server()) :: State.snapshot()
  def snapshot(server) do
    GenServer.call(server, :snapshot)
  end

  @doc """
  Returns the arena info.
  """
  @spec arena_info(GenServer.server()) :: Arena.info()
  def arena_info(server) do
    GenServer.call(server, :arena_info)
  end

  @doc """
  Uses cast to set a players input into the state.
  """
  @spec set_input(GenServer.server(), State.slot(), Input.t()) :: :ok
  def set_input(server, slot, %Input{} = input) when slot in [:p1, :p2] do
    GenServer.cast(server, {:set_input, slot, input})
  end

  @doc """
  The pubsub topic on which this games snapshots are broadcast.
  """
  @spec topic(String.t()) :: String.t()
  def topic(match_id) do
    "match:" <> match_id
  end

  @doc """
  Return a via tuple that can be used to reference the game in the Registry. The
  meta field only matters at registration, later lookups ignore this field.
  """
  @spec via(String.t(), meta() | nil) ::
          {:via, Registry, {Combat.MatchRegistry, String.t(), meta() | nil}}
  def via(id, meta \\ nil) do
    {:via, Registry, {Combat.MatchRegistry, id, meta}}
  end

  ## Callbacks

  @impl true
  def init(opts) do
    id = Keyword.fetch!(opts, :id)
    arena = Keyword.get(opts, :arena, Arenas.maze())
    tick_ms = Keyword.get(opts, :tick_ms, @default_tick_ms)
    next_tick_at = next_tick(System.monotonic_time(:millisecond), tick_ms)
    dt = tick_dt(tick_ms)

    Logger.metadata(match_id: id)

    initial_state = %{
      id: id,
      game: Game.new(arena),
      tick_ms: tick_ms,
      next_tick_at: next_tick_at,
      dt: dt
    }

    put_status(id, initial_state.game.status)

    {:ok, initial_state}
  end

  @impl true
  def handle_call(:start_game, _from, state) do
    started_game = Game.start(state.game)

    if state.game.status != started_game.status do
      Logger.info("Match started")

      put_status(state.id, started_game.status)
    end

    state = %{state | game: started_game}
    {:reply, :ok, state}
  end

  def handle_call(:snapshot, _from, state) do
    {:reply, Game.snapshot(state.game), state}
  end

  def handle_call(:arena_info, _from, state) do
    {:reply, Game.arena_info(state.game), state}
  end

  @impl true
  def handle_cast({:set_input, slot, %Input{} = input}, state) do
    updated_game = Game.set_input(state.game, slot, input)

    {:noreply, %{state | game: updated_game}}
  end

  @impl true
  def handle_info(:tick, state) do
    start = System.monotonic_time()
    game = Game.tick(state.game, state.dt)
    duration = System.monotonic_time() - start

    :telemetry.execute([:combat, :tick], %{duration: duration}, %{match_id: state.id})

    if state.game.status != game.status do
      put_status(state.id, game.status)

      if game.status == :over do
        Logger.info("Match ended")
      end
    end

    Phoenix.PubSub.broadcast(Combat.PubSub, topic(state.id), {:snapshot, Game.snapshot(game)})

    next_tick_at = next_tick(state.next_tick_at, state.tick_ms)

    {:noreply, %{state | game: game, next_tick_at: next_tick_at}}
  end

  defp next_tick(base_time, tick_ms) when is_integer(tick_ms) and tick_ms > 0 do
    now = System.monotonic_time(:millisecond)
    candidate_tick_at = base_time + tick_ms

    next_tick_at =
      if candidate_tick_at < now - 5 * tick_ms do
        Logger.warning("Game server lagging, fell behind by #{now - candidate_tick_at}ms")
        now + tick_ms
      else
        candidate_tick_at
      end

    Process.send_after(self(), :tick, next_tick_at, abs: true)
    next_tick_at
  end

  defp next_tick(_, :manual), do: nil

  defp tick_dt(tick_ms) when is_integer(tick_ms) and tick_ms > 0 do
    tick_ms / 1000
  end

  defp tick_dt(:manual), do: @default_tick_ms / 1000

  defp put_status(id, status) do
    {_new, _old} =
      Registry.update_value(Combat.MatchRegistry, id, fn current ->
        Map.put(current, :status, status)
      end)

    :ok
  end
end
