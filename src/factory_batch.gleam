import gleam/erlang/process.{type Subject}
import gleam/float
import gleam/int
import gleam/otp/actor
import gleam/otp/factory_supervisor as factory

pub fn run(jobs: Int, crash_chance: Float, intensity: Int) {
  process.trap_exits(True)
  let results: Subject(Int) = process.new_subject()
  let assert Ok(started) =
    factory.worker_child(fn(n) {
      let pid = process.spawn(fn() { work(results, n, crash_chance) })
      Ok(actor.Started(pid: pid, data: Nil))
    })
    |> factory.restart_tolerance(intensity: intensity, period: 10)
    |> factory.start
  int.range(from: 1, to: jobs + 1, with: [], run: fn(acc, n) {
    [factory.start_child(started.data, n), ..acc]
  })
}

fn work(results: Subject(Int), n: Int, crash_chance: Float) -> Nil {
  case float.random() <. crash_chance {
    True -> panic as "job failed"
    False -> process.send(results, n)
  }
}
