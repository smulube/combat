defmodule Combat.MatchesTest do
  use ExUnit.Case, async: true

  alias Combat.Matches
  import Combat.AssertionHelpers

  @unknown_id "NOPE"

  describe "create_match/0" do
    setup :create_match

    test "returns the four character id which can be used to find the process and check it exists",
         %{id: id} do
      pid = Matches.whereis(id)
      assert is_pid(pid)
      assert Matches.exists?(id)
      assert String.match?(id, ~r/[ABCDEFGHJKMNPQRSTUVWXYZ]{4}/)
    end

    test "a second game gets a new id", %{id: id} do
      {:ok, new_id} = Matches.create_match(tick_ms: :manual)

      assert new_id != id

      on_exit(fn ->
        Matches.stop_match(new_id)
      end)
    end

    test "whereis returns nil for unknown id" do
      assert nil == Matches.whereis(@unknown_id)
    end

    test "exists? returns false for unknown id" do
      refute Matches.exists?(@unknown_id)
    end
  end

  describe "snapshot/1" do
    setup :create_match

    test "returns the snapshot with valid id", %{id: id} do
      assert {:ok, %{status: "waiting"}} = Matches.snapshot(id)
    end

    test "returns not_found with an unknown id" do
      assert {:error, :not_found} = Matches.snapshot(@unknown_id)
    end
  end

  describe "arena_info/1" do
    setup :create_match

    test "returns the arena info", %{id: id} do
      assert {:ok, _} = Matches.arena_info(id)
    end

    test "returns not_found for an unknown id" do
      assert {:error, :not_found} = Matches.arena_info(@unknown_id)
    end
  end

  describe "start_game/1" do
    setup :create_match

    test "starts the game", %{id: id} do
      assert :ok = Matches.start_game(id)
    end

    test "returns not_found for unknown id" do
      assert {:error, :not_found} = Matches.start_game(@unknown_id)
    end
  end

  describe "list_ids/0" do
    setup :create_match

    test "returns ids", %{id: id} do
      assert Enum.member?(Matches.list_ids(), id)
    end
  end

  describe "stop_match/1" do
    setup :create_match

    test "after match stops whereis eventually returns nil", %{id: id} do
      assert :ok = Matches.stop_match(id)

      assert_eventually(fn ->
        nil == Matches.whereis(id)
      end)
    end

    test "stop for unknown id returns not found" do
      assert {:error, :not_found} = Matches.stop_match(@unknown_id)
    end
  end

  describe "crashes" do
    setup :create_match

    test "game restarts after a crash so gets a new pid", %{id: id} do
      assert pid = Matches.whereis(id)
      Process.exit(pid, :kill)

      assert_eventually(fn ->
        new_pid = Matches.whereis(id)
        is_pid(new_pid) and new_pid != pid
      end)
    end
  end

  describe "list_matches/0" do
    setup :create_match

    test "a new match shows up in list matches as :waiting", %{id: id} do
      assert_eventually(fn ->
        matches = Matches.list_matches()
        {_, %{status: status}} = Enum.find(matches, fn match -> elem(match, 0) == id end)
        status == :waiting
      end)
    end

    test "a new match changes to :playing once it starts", %{id: id} do
      assert :ok = Matches.start_game(id)

      assert_eventually(fn ->
        matches = Matches.list_matches()
        {_, %{status: status}} = Enum.find(matches, fn match -> elem(match, 0) == id end)
        status == :playing
      end)
    end

    test "restarted match gets new metadata", %{id: id} do
      assert :ok = Matches.start_game(id)

      assert [{_id, %{created_at: created_at}}] = Matches.list_matches()

      assert pid = Matches.whereis(id)
      Process.exit(pid, :kill)

      assert_eventually(fn ->
        {_, %{created_at: new_created_at}} =
          Enum.find(Matches.list_matches(), fn match -> elem(match, 0) == id end)

        # :gt when new_created_at after created_at
        DateTime.compare(new_created_at, created_at) == :gt
      end)
    end
  end

  defp create_match(_) do
    {:ok, id} = Matches.create_match(tick_ms: :manual)

    on_exit(fn ->
      Matches.stop_match(id)
    end)

    %{id: id}
  end
end
