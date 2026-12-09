defmodule Combat.Game.Shell do
  @moduledoc """
  Defines the data structure for the shells fired by vehicles when playing the
  game.
  """

  alias Combat.Game.{Vec, State, Arena}

  # the speed of a shell
  @speed 80.0

  # the lifetime of the shell in seconds
  @lifetime 1.5

  # the size of the shell
  @size 1.5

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

  @typedoc """
  Description of a shell as is returned to the browser. Position fields are
  returned rounded to two decimal places.
  """
  @type snapshot() :: %{
          id: pos_integer(),
          x: float(),
          y: float()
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

  @doc """
  Returns the size of the shell.
  """
  @spec size() :: float()
  def size(), do: @size

  @doc """
  Returns the bounds of the shell as a rect.
  """
  @spec bounds(t()) :: Arena.rect()
  def bounds(%__MODULE__{pos: {x, y}}) do
    %{x: x - @size / 2.0, y: y - @size / 2.0, w: @size, h: @size}
  end

  @doc """
  Snapshot a shell in form suitable for sending to clients.
  """
  @spec snapshot(t()) :: snapshot()
  def snapshot(%__MODULE__{} = shell) do
    %{
      id: shell.id,
      x: Float.round(elem(shell.pos, 0), 2),
      y: Float.round(elem(shell.pos, 1), 2)
    }
  end
end
