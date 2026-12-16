# 06 — Supervision & Registry

## Goal

Matches are started on demand under a supervisor and found by their 4-letter room code instead
of a pid. A crash in one match never affects any other match, or the web server. The web layer
gets one tidy public API, `Combat.Matches`.

## Concepts

### Links, exits and why supervisors exist

When you `start_link` a process, the two processes are **linked**: if one dies abnormally, the
other receives an exit signal and (by default) dies too. You saw this at the end of guide 05 when
killing the game also killed your iex shell.

A **supervisor** is a process that *traps exits*. Instead of dying when a child dies, it receives
a message and **restarts the child** according to a strategy. That's the heart of OTP's "let it
crash" philosophy: don't write defensive code for every impossible situation. Let the process
die, and let its supervisor put a known-good one back.

### Restart values

Each child spec has a `restart` value:

| Value | Restarted when it exits with... |
|---|---|
| `:permanent` (default) | any reason, even a normal stop |
| `:transient` | an **abnormal** reason only (a crash), not `:normal` or `:shutdown` |
| `:temporary` | never |

A match that ends normally (game over, everyone left) should stay dead, but one that crashed
should come back. So matches are **`:transient`**. Set it with `use GenServer, restart: :transient`.

The restart value only applies when a child exits **by itself**. When you ask the supervisor to
stop a child with `DynamicSupervisor.terminate_child/2`, the supervisor also removes it from its
list of children, so it is never restarted, whatever its restart value.

Supervisors also have **restart intensity**, `max_restarts` within `max_seconds` (default 3 in 5).
If children crash faster than that, the *supervisor itself* gives up and crashes, escalating to its
parent. This stops infinite crash loops.

### `Supervisor` vs `DynamicSupervisor`

- A `Supervisor` (like the one in `application.ex`) has a **fixed list** of children known at boot.
- A `DynamicSupervisor` starts with **no children** and has them added at runtime with
  `DynamicSupervisor.start_child/2`. That's exactly what we want for matches created when someone
  clicks "New game".

### Registry: names for dynamic processes

You can't give each match an atom name (`:"match_QXKB"`), because atoms are never
garbage-collected and you'd leak one per match forever. **`Registry`** is a local key/value store
of processes. It maps any term (our match id string) to a pid, and it **removes the entry
automatically** when the process dies.

You use it through a **via tuple**, which any GenServer function accepts wherever it wants a name
or pid:

```elixir
{:via, Registry, {Combat.MatchRegistry, "QXKB"}}
```

Two great properties:

1. `GenServer.start_link(..., name: via)` **fails** with `{:error, {:already_started, pid}}` if the
   key is taken. Uniqueness is enforced atomically, with no race window.
2. `GenServer.call(via, ...)` looks up the pid for you.

## Steps

### 1. Add the Registry and DynamicSupervisor to the tree

In `lib/combat/application.ex`, add **before** `CombatWeb.Endpoint`:

```elixir
{Registry, keys: :unique, name: Combat.MatchRegistry},
{DynamicSupervisor, name: Combat.MatchSupervisor, strategy: :one_for_one},
```

Order matters. Children start top to bottom and shut down bottom to top. The endpoint (which
accepts players) must start *after* the things it relies on, and stop *before* them.

### 2. Register game servers by id

In `Combat.GameServer`:

- `use GenServer, restart: :transient`.
- Add `via(id)`, which returns the via tuple above.
- `start_link/1` always passes `name: via(id)`, so drop the `:name` option from guide 05.
- Client functions keep taking a `server` argument. A pid and a via tuple both work, so the
  existing tests keep passing.

### 3. `Combat.Matches` (`lib/combat/matches.ex`): the public API

The web layer will **only** talk to this module and never to `GameServer` directly.

| Function | Returns | Notes |
|---|---|---|
| `create_match(opts \\ [])` | `{:ok, id}` | Generates an id and starts a child under `Combat.MatchSupervisor`. Other `opts` (e.g. `tick_ms: :manual`, `arena:`) are forwarded to `GameServer.start_link/1`, which tests rely on |
| `whereis(id)` | `pid \| nil` | `Registry.lookup/2` |
| `exists?(id)` | boolean | |
| `list_ids()` | `[id]` | Registry select. See the hint |
| `set_input(id, slot, input)` | `:ok` | Delegates via `GameServer.via(id)` |
| `start_game(id)`, `snapshot(id)`, `arena_info(id)` | | Delegate |
| `stop_match(id)` | `:ok \| {:error, :not_found}` | `DynamicSupervisor.terminate_child/2` |

**Room codes:** 4 random letters from an alphabet without confusable letters (say no `I`, `O`,
`L`). On `{:error, {:already_started, _}}`, try again with a new code (recursion with a retry
limit). You don't need to check whether a code is free *before* starting. Let the Registry be
the source of truth.

<details><summary>Hint: generating the code</summary>

`for _ <- 1..4, into: "", do: <<Enum.random(@alphabet)>>` where `@alphabet` is a charlist like
`~c"ABCDEFGHJKMNPQRSTUVWXYZ"`. Note that `<<char>>` turns a codepoint into a one-byte binary.
</details>

<details><summary>Hint: listing all registry keys</summary>

```elixir
Registry.select(Combat.MatchRegistry, [{{:"$1", :_, :_}, [], [:"$1"]}])
```

That's an ETS match spec: "for every `{key, pid, value}`, return the key". Match specs look
alien. Read the `Registry.select/2` docs once and move on.
</details>

### 4. Calling a match that doesn't exist

Try in iex: `GenServer.call(GameServer.via("NOPE"), :snapshot)`. It **exits** (it isn't an
exception you can `rescue`) with `{:noproc, ...}`. Meanwhile `GenServer.cast` to a missing name
silently does nothing.

Decide on your API's contract. A good one:

- `snapshot/1`, `arena_info/1` and `start_game/1` return `{:ok, result} | {:error, :not_found}`.
  Wrap the call in `try ... catch :exit, {:noproc, _} -> {:error, :not_found}`. Checking
  `whereis/1` first is **not** enough, because the process could die between the check and the
  call. Think it through: why?
- `set_input/3` stays a fire-and-forget `:ok`.

## Tests (`test/combat/matches_test.exs`)

Matches now run under the *application's* supervisor rather than the test's, so they outlive each
test. Clean up with `on_exit(fn -> Matches.stop_match(id) end)`. Don't use `async: true` for tests
that list *all* matches.

- `create_match/0` returns a 4-letter id, and `whereis/1` finds a pid.
- Two `create_match/0` calls give different ids.
- `snapshot("NOPE")` returns `{:error, :not_found}`. Pick an unknown id that `create_match` can
  never generate (`"NOPE"` contains an `O`, which the alphabet leaves out), so the test can't
  collide with a real match by chance.
- **The crash test:** get the pid, `Process.exit(pid, :kill)`, then wait until `whereis/1`
  returns a **different pid**. Use a small polling helper with a timeout. Never use a bare
  `Process.sleep`. Make sure the condition you wait for rules out `nil`: for a moment after the
  kill, the old entry is gone and the new process isn't registered yet, and `nil != old_pid` would
  pass without anything having restarted.
- `stop_match/1` makes `whereis/1` (eventually) return `nil`. The Registry removes entries
  asynchronously, so wait for it with the same polling helper. The match stays stopped because
  `terminate_child/2` removes it from the supervisor, **not** because of `:transient`: this test
  passes with any restart value.
- **Optional, the `:transient` test:** stop the match with `GenServer.stop(pid)` instead. That
  exits with `:normal` without going through the supervisor, which is exactly the case
  `:transient` handles. Check that no **new** pid appears under the id.

<details><summary>Hint: proving nothing restarted</summary>

A negative ("no restart happened") has no event to wait for. After `GenServer.stop(pid)` returns
(it waits for the process to die), make a synchronous call to the supervisor, such as
`DynamicSupervisor.which_children(Combat.MatchSupervisor)`. A restart would have re-registered the
id before that call returns, so now `whereis(id)` must be `nil` or the old pid (if the Registry
hasn't caught up), never a different live pid.

Prove the test can fail: temporarily switch `GameServer` to `restart: :permanent` and run it.
</details>

## Checkpoint

In `iex -S mix`:

```elixir
iex> {:ok, id} = Combat.Matches.create_match()
iex> pid = Combat.Matches.whereis(id)
iex> Process.exit(pid, :kill)
iex> Combat.Matches.whereis(id)        # a new pid! And your shell survived this time.
iex> DynamicSupervisor.count_children(Combat.MatchSupervisor)
```

Think about what the restart *means*. The new process has a **fresh** game, so the scores are
gone. For a 2-minute arcade round that's acceptable. Write down what you'd do if it weren't. (One
idea: write the state to ETS every N ticks and reload it in `init`.)

## Stretch goals

- Open LiveDashboard (http://localhost:4000/dev/dashboard) next to your iex shell. Start a few
  matches, then find them in the *Processes* tab (sort by name, or look under
  `Combat.MatchSupervisor` in the *Applications* tab's tree). Kill one from iex and watch a
  replacement appear with a new pid.
- Put the registry value to use. Every entry is `{key, pid, value}`, and today the value is `nil`.
  Store a small metadata map instead (mode, creation time, status), so a lobby can list matches
  by reading the Registry rather than calling every game:
  - **At registration:** a via tuple can carry a value, `{:via, Registry, {registry, key, value}}`.
    Use that form in `start_link`, and keep `via/1` for lookups (they ignore the value).
  - **Later, when it changes:** call `Registry.update_value/3` from **inside** `GameServer` (only
    the owning process may update its entry), e.g. when the status goes from waiting to playing.
  - **Reading it:** add a function next to `list_ids/0` that returns `[{id, meta}]` with a
    `Registry.select/2` match spec that also captures the value.

  The value is only as fresh as the last update, and a restarted match registers again with fresh
  metadata. Guide 09 uses this to list open matches on the home page.

Next: [07 — Channels & PubSub](07-channels-and-pubsub.md)
