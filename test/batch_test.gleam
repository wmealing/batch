import batch_sup
import counter
import gleam/erlang/process
import gleam/int
import gleam/list
import gleam/otp/actor
import gleam/otp/static_supervisor as supervisor
import gleam/result
import gleeunit
import result_batch

pub fn main() -> Nil {
  gleeunit.main()
}

pub fn no_crashes_all_done_test() {
  let reply = process.new_subject()
  process.spawn_unlinked(fn() { process.send(reply, batch_sup.run(30, 0.0, 5)) })
  assert process.receive(reply, 5000)
    == Ok(
      batch_sup.AllDone(int.range(from: 30, to: 0, with: [], run: list.prepend)),
    )
}

pub fn always_crashing_gives_up_test() {
  let reply = process.new_subject()
  process.spawn_unlinked(fn() { process.send(reply, batch_sup.run(5, 1.0, 3)) })
  assert process.receive(reply, 5000) == Ok(batch_sup.SupervisorGaveUp([]))
}

pub fn result_batch_no_failures_test() {
  let #(finished, gave_up) =
    result_batch.run(jobs: 10, crash_chance: 0.0, retries: 0)
    |> result.partition
  assert list.length(finished) == 10
  assert gave_up == []
}

pub fn result_batch_always_failing_test() {
  let #(finished, gave_up) =
    result_batch.run(jobs: 10, crash_chance: 1.0, retries: 2)
    |> result.partition
  assert finished == []
  assert list.length(gave_up) == 10
}

pub fn named_counter_survives_restart_test() {
  let name = process.new_name("test_counter")
  let assert Ok(_) =
    supervisor.new(supervisor.OneForOne)
    |> supervisor.add(counter.supervised(name))
    |> supervisor.start
  let subject = process.named_subject(name)
  actor.send(subject, counter.Increment)
  let assert Ok(pid) = process.subject_owner(subject)
  process.kill(pid)
  process.sleep(100)
  // the name reaches the restarted counter, but its state is gone
  assert actor.call(subject, waiting: 500, sending: counter.Get) == 0
}
