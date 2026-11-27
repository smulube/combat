defmodule Combat.GameHelpers do
  @moduledoc false

  alias Combat.Game.State

  @doc """
  Update a tank in the state with the given keyword args.
  """
  @spec update_tank(State.t(), State.slot(), keyword()) :: State.t()
  def update_tank(%State{} = state, slot, fields) do
    tank = struct!(state.tanks[slot], fields)
    %{state | tanks: Map.put(state.tanks, slot, tank)}
  end
end
