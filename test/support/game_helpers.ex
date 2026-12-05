defmodule Combat.GameHelpers do
  @moduledoc false

  alias Combat.Game
  alias Combat.Game.State

  @doc """
  Update a tank in the state with the given keyword args.
  """
  @spec update_tank(State.t(), State.slot(), keyword()) :: State.t()
  def update_tank(%State{} = state, slot, fields) do
    tank = struct!(state.tanks[slot], fields)
    %{state | tanks: Map.put(state.tanks, slot, tank)}
  end

  @doc """
  Run the given number of ticks and return a slice of states containing all
  intermediate states.
  """
  @spec run_history(State.t(), pos_integer(), float()) :: [State.t()]
  def run_history(state, ticks, dt \\ 1 / 30),
    do: Enum.scan(1..ticks, state, fn _, s -> Game.tick(s, dt) end)

  @doc """
  Run the give nnumber of ticks and return the final state.
  """
  @spec run(State.t(), pos_integer(), float()) :: State.t()
  def run(state, ticks, dt \\ 1 / 30), do: run_history(state, ticks, dt) |> List.last()
end
