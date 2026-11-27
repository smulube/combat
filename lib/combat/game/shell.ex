defmodule Combat.Game.Shell do
  @moduledoc """
  Defines the data structure for the shells fired by vehicles when playing the
  game.
  """

  alias Combat.Game.{Vec, State}

  # the speed of a shell
  @speed 80.0

  # the lifetime of the shell in seconds
  @lifetime 1.5

  @enforce_keys [:id, :owner, :pos, :vel, :ttl]
  defstruct [:id, :owner, :pos, :vel, :ttl]

  @typedoc """
  A shell fired by a player. The vel field in the struct reuses the base Vec.t()
  type, however the values it holds will be in units/second not a simple `x, y`
  position.
  """
  @type t() :: %__MODULE__{
          id: pos_integer(),
          owner: State.slot(),
          pos: Vec.t(),
          vel: Vec.t(),
          ttl: float()
        }

  @doc """
  Returns the speed attribute of the shell.
  """
  @spec speed() :: float()
  def speed(), do: @speed

  @doc """
  Returns the lifetime in seconds of the shell.
  """
  @spec lifetime() :: float()
  def lifetime(), do: @lifetime
end
