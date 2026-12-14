defmodule Combat.AssertionHelpers do
  @moduledoc false

  # brings `flunk`
  import ExUnit.Assertions

  @eventually_tick 10

  @doc """
  Returns truthy value if the given check function eventually returns a truthy
  value when called. If the test never returns true this will flunk a test case
  within which it was used.
  """
  @spec assert_eventually((-> any()), pos_integer()) :: any()
  def assert_eventually(check, wait_for \\ 500) do
    eventually(check, wait_for, wait_for)
  end

  defp eventually(check, duration, remaining) when remaining <= 0 do
    if result = check.() do
      result
    else
      flunk("condition not met within #{duration}ms")
    end
  end

  defp eventually(check, duration, remaining) do
    if result = check.() do
      result
    else
      Process.sleep(@eventually_tick)
      eventually(check, duration, remaining - @eventually_tick)
    end
  end
end
