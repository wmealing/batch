import gleam/erlang/process.{type Pid, type Selector, type Subject}
import gleam/float
import gleam/int
import gleam/list
import gleam/otp/actor
import gleam/otp/static_supervisor as supervisor
import gleam/otp/supervision

pub type Outcome {
  AllDone(done: List(Int))
  SupervisorGaveUp(done: List(Int))
}

type Event {
  JobDone(Int)
  Exited(Pid)
}

/// Run `jobs` jobs, each crashing with probability `crash_chance`, under a
/// one-for-one supervisor allowing `intensity` restarts per 10 seconds.
pub fn run(
  jobs jobs: Int,
  crash_chance crash_chance: Float,
  intensity intensity: Int,
) -> Outcome {
  process.trap_exits(True)
  let results = process.new_subject()

  let builder =
    supervisor.new(supervisor.OneForOne)
    |> supervisor.restart_tolerance(intensity: intensity, period: 10)

  let assert Ok(started) =
    int.range(from: 1, to: jobs + 1, with: builder, run: fn(builder, n) {
      supervisor.add(builder, job(results, n, crash_chance))
    })
    |> supervisor.start

  let selector =
    process.new_selector()
    |> process.select_map(results, JobDone)
    |> process.select_trapped_exits(fn(exit) { Exited(exit.pid) })

  let outcome = collect(selector, started.pid, jobs, [])
  process.send_exit(started.pid)
  outcome
}

fn job(
  results: Subject(Int),
  n: Int,
  crash_chance: Float,
) -> supervision.ChildSpecification(Nil) {
  supervision.worker(fn() {
    let pid = process.spawn(fn() { work(results, n, crash_chance) })
    Ok(actor.Started(pid: pid, data: Nil))
  })
  |> supervision.restart(supervision.Transient)
}

fn work(results: Subject(Int), n: Int, crash_chance: Float) -> Nil {
  case float.random() <. crash_chance {
    True -> panic as "job failed"
    False -> process.send(results, n)
  }
}

fn collect(
  selector: Selector(Event),
  sup: Pid,
  remaining: Int,
  done: List(Int),
) -> Outcome {
  case remaining {
    0 -> AllDone(list.sort(done, int.compare))
    _ ->
      case process.selector_receive_forever(selector) {
        JobDone(n) -> collect(selector, sup, remaining - 1, [n, ..done])
        Exited(pid) if pid == sup ->
          SupervisorGaveUp(list.sort(done, int.compare))
        Exited(_) -> collect(selector, sup, remaining, done)
      }
  }
}
