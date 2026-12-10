defmodule Combat.GameServer do
  use GenServer

  alias Combat.Game
  alias Combat.Game.{Arenas, Arena, State}

  @typedoc """
  The permitted options that can be passed to start_link
  """
  @type option() ::
          {:id, String.t()}
          | {:tick_ms, pos_integer()}
          | {:tick_ms, :manual}
          | {:arena, Arena.t()}
          | {:name, GenServer.name()}

  @typedoc false
  @type state() :: %{
          id: String.t(),
          game: State.t(),
          tick_ms: integer() | :manual,
          next_tick_at: integer() | nil
        }

  @default_tick_ms 33

  @spec start_link([option()]) :: GenServer.on_start()
  def start_link(opts) do
    {genserver_opts, init_opts} = Keyword.split(opts, [:name])

    GenServer.start_link(__MODULE__, init_opts, genserver_opts)
  end

  ## Callbacks

  @impl true
  def init(opts) do
    id = Keyword.fetch!(opts, :id)
    arena = Keyword.get(opts, :arena, Arenas.maze())
    tick_ms = Keyword.get(opts, :tick_ms, @default_tick_ms)
    next_tick_at = next_tick(System.monotonic_time(:millisecond), tick_ms)

    initial_state = %{
      id: id,
      game: Game.new(arena),
      tick_ms: tick_ms,
      next_tick_at: next_tick_at
    }

    {:ok, initial_state}
  end

  defp next_tick(base_time, tick_ms) when is_integer(tick_ms) do
    next_tick_at = base_time + tick_ms
    Process.send_after(self(), :tick, next_tick_at, abs: true)
    next_tick_at
  end

  defp next_tick(_, :manual), do: nil
end
