import batch_sup
import counter
import factory_batch
import gleam/erlang/atom.{type Atom}
import gleam/erlang/process
import gleam/int
import gleam/io
import gleam/list
import gleam/otp/actor
import gleam/otp/static_supervisor as supervisor
import gleam/otp/supervision
import gleam/result
import gleam/string
import result_batch

@external(erlang, "logger", "set_primary_config")
fn set_primary_config(key: Atom, value: Atom) -> Nil

pub fn main() -> Nil {
  set_primary_config(atom.create("level"), atom.create("none"))

  io.println(string.inspect(trial(30, 0.0, 5)))
  io.println(string.inspect(trial(30, 0.3, 5)))
  io.println(string.inspect(trial(30, 0.3, 50)))

  list.each([1, 2, 5, 10, 13, 15, 20, 30], fn(intensity) {
    let gave_up =
      int.range(from: 0, to: 1000, with: 0, run: fn(count, _) {
        case trial(30, 0.3, intensity) {
          batch_sup.SupervisorGaveUp(_) -> count + 1
          batch_sup.AllDone(_) -> count
        }
      })
    io.println(
      "intensity "
      <> int.to_string(intensity)
      <> ": gave up "
      <> int.to_string(gave_up)
      <> "/1000",
    )
  })

  stale_subject()
  named_subject()
  results_not_crashes()
  factory_after_giving_up()
}

/// Expected failures as values: no supervisor, per-job retries.
fn results_not_crashes() -> Nil {
  let #(finished, gave_up) =
    result_batch.run(jobs: 30, crash_chance: 0.5, retries: 2)
    |> result.partition
  io.println(
    "result_batch: finished "
    <> int.to_string(list.length(finished))
    <> ", gave up "
    <> string.inspect(gave_up),
  )
}

/// Adding jobs to a factory supervisor that has already given up kills the
/// caller rather than returning an Error.
fn factory_after_giving_up() -> Nil {
  let reply = process.new_subject()
  let pid =
    process.spawn_unlinked(fn() {
      factory_batch.run(30, 0.3, 5)
      process.send(reply, "every start_child returned")
    })
  let monitor = process.monitor(pid)
  let selector =
    process.new_selector()
    |> process.select(reply)
    |> process.select_specific_monitor(monitor, fn(down) {
      "run process died: " <> string.inspect(down.reason)
    })
  io.println(
    "factory_batch: "
    <> string.inspect(process.selector_receive(selector, 5000)),
  )
}

/// Run one batch in its own process so each trial starts with an empty
/// mailbox and a fresh exit-trapping process.
fn trial(jobs: Int, crash_chance: Float, intensity: Int) -> batch_sup.Outcome {
  let reply = process.new_subject()
  process.spawn_unlinked(fn() {
    process.send(reply, batch_sup.run(jobs, crash_chance, intensity))
  })
  let assert Ok(outcome) = process.receive(reply, 60_000)
  outcome
}

/// Supervise an unnamed counter, kill it, and use the subject we got at start.
fn stale_subject() -> Nil {
  let child_subject = process.new_subject()
  let assert Ok(_) =
    supervisor.new(supervisor.OneForOne)
    |> supervisor.add(
      supervision.worker(fn() {
        let result = counter.start()
        case result {
          Ok(started) -> process.send(child_subject, started.data)
          Error(_) -> Nil
        }
        result
      }),
    )
    |> supervisor.start
  let assert Ok(first) = process.receive(child_subject, 1000)

  actor.send(first, counter.Increment)
  let assert Ok(pid) = process.subject_owner(first)
  process.kill(pid)
  process.sleep(100)

  let assert Ok(second) = process.receive(child_subject, 1000)
  io.println(
    "unnamed: old subject owner alive? "
    <> string.inspect(process.is_alive(pid))
    <> ", restarted under new pid? "
    <> string.inspect(process.subject_owner(second) != Ok(pid)),
  )
  let reply = process.new_subject()
  actor.send(first, counter.Get(reply))
  io.println(
    "unnamed: Get via old subject -> "
    <> string.inspect(process.receive(reply, 500)),
  )
}

/// Same again, but the counter is registered under a name.
fn named_subject() -> Nil {
  let name = process.new_name("counter")
  let assert Ok(_) =
    supervisor.new(supervisor.OneForOne)
    |> supervisor.add(counter.supervised(name))
    |> supervisor.start
  let subject = process.named_subject(name)

  actor.send(subject, counter.Increment)
  actor.send(subject, counter.Increment)
  let assert Ok(pid) = process.subject_owner(subject)
  process.kill(pid)
  process.sleep(100)

  let count = actor.call(subject, waiting: 500, sending: counter.Get)
  io.println(
    "named: Get via named subject after restart -> " <> int.to_string(count),
  )
}
