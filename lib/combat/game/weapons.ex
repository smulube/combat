defmodule Combat.Game.Weapons do
  @moduledoc """
  Weapons is a module that handles firing shells from the tanks.
  """

  alias Combat.Game.{State, Shell, Vec, Tank, Input}

  @doc """
  Fires shells from either or both tanks depending on current inputs.
  """
  @spec fire_shells(State.t()) :: State.t()
  def fire_shells(%State{} = state) do
    Enum.reduce([:p1, :p2], state, fn slot, game ->
      maybe_fire(game, slot)
    end)
  end

  @spec maybe_fire(State.t(), State.slot()) :: State.t()
  defp maybe_fire(%State{} = state, slot) do
    tank = state.tanks[slot]
    input = state.inputs[slot]

    if can_fire?(tank, input, state.shells) do
      tank = %{tank | reload: Tank.reload_time()}

      %{
        state
        | shells: [new_shell(tank, state.next_id) | state.shells],
          next_id: state.next_id + 1,
          tanks: Map.put(state.tanks, slot, tank),
          events: state.events ++ [%{type: :fire, by: slot}]
      }
    else
      state
    end
  end

  # determine if a tank can fire. The rules for this are that a tank can fire
  # if: its input has `fire = true`, `reload == 0.0`, `spin == 0.0` and no shell
  # for the tank is currently alive.
  @spec can_fire?(Tank.t(), Input.t(), [Shell.t()]) :: boolean()
  defp can_fire?(%Tank{reload: +0.0, spin: +0.0} = tank, %Input{fire: true}, shells) do
    not Enum.any?(shells, fn shell ->
      tank.id == shell.owner
    end)
  end

  defp can_fire?(_, _, _), do: false

  @spec new_shell(Tank.t(), pos_integer()) :: Shell.t()
  defp new_shell(%Tank{} = tank, id) do
    dir = Vec.from_dir(tank.dir)

    %Shell{
      id: id,
      owner: tank.id,
      vel: Vec.scale(dir, Shell.speed()),
      ttl: Shell.lifetime(),
      pos:
        dir
        |> Vec.scale(Tank.size() / 2.0 + 1.0)
        |> Vec.add(tank.pos)
    }
  end
end
