*This project has been created as part of the 42 curriculum by rarabeto.*

# Codexion — Concurrency & Resource Synchronization with POSIX Threads

## 1. Description

**Codexion** is a high-performance concurrent system simulation developed in C for the 42 curriculum. Inspired by Dijkstra's classic **Dining Philosophers** concurrency dilemma, Codexion models an inclusive circular co-working hub where multiple developers (**coders**) cycle between compiling quantum code, debugging, and refactoring while competing for a limited set of shared **USB dongles**.

### The Technical Challenge
In a shared development space with $N$ coders sitting in a circular arrangement, there are exactly $N$ USB dongles available on the table—one placed between each adjacent pair of coders. Compiling quantum code requires a coder to acquire **two dongles simultaneously** (one in their left hand, one in their right hand).

Without sophisticated synchronization and fair scheduling:
- **Deadlocks** occur when adjacent coders acquire one dongle each and wait indefinitely for the second.
- **Race conditions** cause corrupted resource states or double-allocation of hardware dongles.
- **Starvation & Burnout** occur when high contention prevents a coder from acquiring dongles before their strict `time_to_burnout` deadline expires, triggering an immediate application failure.

### The Solution: Multi-Threaded Arbitration & Priority Heap Scheduling
To achieve deterministic, deadlock-free execution and zero burnout under feasible workload parameters, **Codexion** combines:
- **POSIX Mutexes & Condition Variables**: Each dongle state is guarded by an individual `pthread_mutex_t`, paired with `pthread_cond_t` signaling for thread-safe sleeping and wakeup.
- **Custom Min-Heap Priority Queue**: Custom $\mathcal{O}(\log N)$ priority queue implementations enforce fair resource allocation according to either **FIFO** (First-In, First-Out) or **EDF** (Earliest Deadline First) arbitration policies.
- **1 ms Cooldown Tracking**: Atomic timestamp validation enforces a mandatory cooldown period (`dongle_cooldown`) after a dongle is released before it can be re-acquired.
- **Dedicated Real-Time Monitor Thread**: A high-frequency monitoring thread continuously evaluates coder deadlines via `gettimeofday()`, guaranteeing burnout detection and log emission within a strict 10 ms tolerance window.

Given command-line execution parameters, the system orchestrates thread lifecycles and outputs serialized, microsecond-accurate status logs:
```text
0 1 has taken a dongle
1 1 has taken a dongle
1 1 is compiling
201 1 is debugging
401 1 is refactoring
402 2 has taken a dongle
403 2 has taken a dongle
403 2 is compiling
```

---

## 2. Instructions & Environment Setup

### Prerequisites & Dependencies
- **Operating System**: Linux or POSIX-compliant Unix environment.
- **C Compiler**: `cc` (GCC or Clang) supporting C99.
- **Libraries**: POSIX Threads library (`-pthread`) and Standard C Library (`libc`).
- **Build System**: GNU `make`.

### Compilation & Build Flags
The project is compiled using mandatory strict error flags:
```bash
# Clone repository and enter directory
cd codexion

# Compile project binary
make
```

All source files are compiled with flags `-Wall -Wextra -Werror -pthread`.

### Execution Command Syntax
The `codexion` executable accepts exactly 8 mandatory command-line arguments:
```bash
./codexion number_of_coders time_to_burnout time_to_compile time_to_debug time_to_refactor number_of_compiles_required dongle_cooldown scheduler
```

#### Argument Specification Matrix

| Argument Index | Parameter Name | Type / Constraints | Description |
| :--- | :--- | :--- | :--- |
| `argv[1]` | `number_of_coders` | Integer ($> 0$) | Total number of coders and shared USB dongles. |
| `argv[2]` | `time_to_burnout` | Long Integer ($> 0$, ms) | Max time allowed between compile starts before burnout. |
| `argv[3]` | `time_to_compile` | Long Integer ($> 0$, ms) | Duration a coder holds 2 dongles to compile code. |
| `argv[4]` | `time_to_debug` | Long Integer ($> 0$, ms) | Duration spent debugging after releasing dongles. |
| `argv[5]` | `time_to_refactor` | Long Integer ($> 0$, ms) | Duration spent refactoring before attempting next compile. |
| `argv[6]` | `number_of_compiles_required` | Integer ($> 0$) | Target compiles per coder. Simulation stops when all reach it. |
| `argv[7]` | `dongle_cooldown` | Long Integer ($\ge 0$, ms) | Required cooldown duration before a released dongle is reusable. |
| `argv[8]` | `scheduler` | String (`"fifo"` \| `"edf"`) | Resource arbitration policy (`fifo` or `edf`). |

### Makefile Target Matrix

| Target | Command | Description |
| :--- | :--- | :--- |
| `make` / `make all` | `cc -Wall -Wextra -Werror -pthread ...` | Compiles source files and creates the `codexion` executable. |
| `make clean` | `rm -f $(OBJS)` | Removes compiled object files (`.o`). |
| `make fclean` | `make clean && rm -f codexion` | Removes object files and the final `codexion` binary. |
| `make re` | `make fclean && make all` | Rebuilds the complete project from scratch. |
| `make bonus` | `make all` | Compiles mandatory and bonus features. |

---

## 3. Algorithmic Strategy & Architecture

The system coordinates coder thread routines, resource queues, arbitration heaps, and monitor checks through a modular architecture.

### Concurrency Execution Pipeline

1. **Initialization & Parsing Phase**:
   - `parse.c` validates all 8 CLI arguments, ensuring integer bounds, non-negative timing values, and strict string matching for `fifo` or `edf`.
   - `init.c` allocates main shared memory structures, initializing $N$ dongles, $N$ condition variables, and global mutex locks (`log_mutex`, `state_mutex`).

2. **Thread Spawning & Startup**:
   - `coder_init.c` spawns $N$ coder threads via `pthread_create()`.
   - `monitor.c` spawns a dedicated background monitor thread to track burnout deadlines continuously.

3. **Coder State Lifecycle Loop**:
   - **Requesting Dongles**: The coder requests both adjacent dongles, enqueuing a request node into the arbitration Min-Heap (`heap.c`).
   - **Waiting on Condition**: Coder thread blocks on `pthread_cond_wait()` until the arbitration policy grants priority and both dongles clear their `dongle_cooldown`.
   - **Dual Dongle Acquisition**: Upon waking, the coder locks both dongles atomically in address-sorted order, logs `X has taken a dongle` (twice), logs `X is compiling`, updates `last_compile_start`, and sleeps for `time_to_compile`.
   - **Releasing & Cooldown**: Coder releases both dongles, sets their `cooldown_until` timestamp ($T_{\text{now}} + T_{\text{cooldown}}$), and signals waiting threads via `pthread_cond_broadcast()`.
   - **Debugging & Refactoring**: Coder logs `X is debugging`, sleeps for `time_to_debug`, logs `X is refactoring`, sleeps for `time_to_refactor`, and loops back to request dongles.

4. **Monitor & Termination Phase**:
   - The monitor thread continuously calculates $T_{\text{elapsed}} = T_{\text{now}} - T_{\text{last\_compile\_start}}$ for every coder.
   - If $T_{\text{elapsed}} \ge T_{\text{burnout}}$, the monitor logs `timestamp X burned out` within 10 ms, sets `simulation_ended = 1`, and stops the program.
   - If all coders reach `number_of_compiles_required`, the simulation exits cleanly.

### Module Structure & Responsibilities

| File Module | Primary Responsibility | Key Functions / Primitives |
| :--- | :--- | :--- |
| `main.c` | Entry point & workflow orchestrator | `main()` |
| `parse.c` | Argument validation & number conversion | `parse_arguments()`, `ft_atoi()`, `ft_atol()` |
| `init.c` / `coder_init.c` | Shared state allocation & thread spawning | `init_data()`, `init_coders()`, `pthread_create()` |
| `coder.c` / `run.c` | Coder thread lifecycle loop | `coder_routine()`, `coder_compile()`, `coder_debug()` |
| `dongle.c` / `dongle_wait.c` | Dongle reservation & cooldown lock | `acquire_dongles()`, `release_dongles()`, `check_cooldown()` |
| `heap.c` / `heap_utils.c` | Binary Min-Heap priority arbitration | `heap_insert()`, `heap_extract_min()`, `heap_compare()` |
| `monitor.c` / `stop.c` | Real-time burnout monitoring & cleanup | `monitor_routine()`, `cleanup_simulation()` |
| `log.c` / `time.c` | Serialized logging & timestamping | `log_status()`, `get_time_in_ms()` |

---

## 4. Blocking Cases Handled

The architecture of Codexion explicitly addresses and resolves all classic concurrency failure modes:

### 1. Deadlock Prevention & Coffman's Conditions
Deadlocks occur when four specific Coffman conditions are simultaneously met. Codexion systematically breaks these conditions:
- **Mutual Exclusion**: Required because physical USB dongles cannot be duplicated. Guarded via `pthread_mutex_t`.
- **Hold and Wait Avoidance**: A coder thread is not allowed to grab one dongle and block indefinitely while holding it if the second dongle is unavailable. Threads register intent in the arbitration queue and acquire both dongles in address-sorted order (lower-indexed dongle ID first, higher-indexed dongle ID second), breaking hold-and-wait dependencies.
- **No Preemption**: Hardware dongles cannot be forcefully preempted mid-compilation without corrupting state.
- **Circular Wait Elimination**: Enforced by strict asymmetric dongle ordering:
  - For coder $i$ with left dongle $i$ and right dongle $(i \% N) + 1$, the thread always locks $\min(\text{left}, \text{right})$ before locking $\max(\text{left}, \text{right})$.
  - For coder $N$, the acquisition order naturally flips, preventing circular wait graphs.

### 2. Starvation Prevention & Scheduling Fairness
- **FIFO Policy**: Requests are served strictly in order of arrival time ($T_{\text{request}}$). No thread can be bypassed by subsequent requests, establishing a deterministic upper bound on waiting times.
- **EDF Policy**: Priority is given to the coder with the earliest deadline ($D_i = T_{\text{last\_compile}} + T_{\text{burnout}}$). Threads closest to burning out move to the top of the Min-Heap, preventing starvation under feasible parameters.

### 3. Dongle Cooldown Handling
- When coder $A$ releases a dongle, its timestamp is updated: $T_{\text{cooldown\_until}} = T_{\text{now}} + T_{\text{cooldown}}$.
- Coder $B$ attempting acquisition checks if $T_{\text{now}} < T_{\text{cooldown\_until}}$.
- If the cooldown is active, the thread sleeps until expiration without spinning, ensuring zero CPU waste while preventing premature resource allocation.

### 4. Precise Burnout Detection & 10 ms Log Guarantee
- The dedicated monitor thread runs a high-frequency polling loop with a 1 ms sleep interval.
- It calculates $T_{\text{elapsed}} = T_{\text{now}} - T_{\text{last\_compile\_start}}$ for each coder.
- If $T_{\text{elapsed}} \ge T_{\text{burnout}}$, the monitor locks `log_mutex`, prints `timestamp X burned out`, sets `simulation_ended = 1`, and stops execution.
- This guarantees that burnout logs are printed well within the mandatory 10 ms tolerance window.

### 5. Thread-Safe Log Serialization
- Unprotected concurrent logging causes garbled output on stdout (e.g., `100 1 100 2 has taken a dongleis compiling`).
- Every call to `printf` inside `log_status()` is guarded by `pthread_mutex_lock(&data->log_mutex)`, ensuring completely atomic and legible output logs.

### 6. Single Coder (`N = 1`): Dongle Aliasing & Feasibility Rules
With exactly one coder, its left and right dongles are the same one: `left = 0`, `right = (0 + 1) % 1 = 0`, so `c->first == c->second == &dongles[0]`. A naive acquisition path would lock the same non-recursive mutex twice from the same thread and self-deadlock.

**Handled behavior**: when both pointers alias, `dongles_take()` short-circuits to a single-dongle path — one heap push, one claim (`taken = 1`), one unlock. The unique dongle acts as both hands, so the coder compiles, and the simulation terminates cleanly when the compile target is reached (the monitor's `all_done()` sets the stop flag).

Feasibility for `N = 1` — the compile cycle is:
$$T_{\text{cycle}} = T_{\text{compile}} + T_{\text{cooldown}} + T_{\text{debug}} + T_{\text{refactor}}$$

Because each compile start resets the burnout clock, no burnout occurs as long as $T_{\text{cycle}} \le T_{\text{burnout}}$ (the strict `>` comparison in the monitor makes an exact equality survive — e.g. `1 600 200 200 200 10 400 fifo`: cycle 200 + 400 = 600 = `time_to_burnout`, compile starts every 600 ms, never exceeded). If $T_{\text{cycle}} > T_{\text{burnout}}$, the coder burns out at the deadline and the program exits cleanly.

```bash
$ ./codexion 1 600 200 200 200 10 400 fifo
# 10 compiles, starts at 0, 600, 1200, ..., clean exit (no burnout)
$ ./codexion 1 300 200 200 200 10 400 fifo
# cycle 800 > 300: burnout at ~301, clean exit
```

Feasibility for `N = 2`: both coders need the same two dongles, so compilations are strictly serialized and each dongle cycle costs $T_{\text{compile}} + T_{\text{cooldown}}$ per slot. Each coder therefore restarts only every $2 \times (T_{\text{compile}} + T_{\text{cooldown}})$:

$$T_{\text{burnout}} \ge 2 \times (T_{\text{compile}} + T_{\text{cooldown}}) \quad \text{(plus margin)}$$

For example `2 600 200 200 200 10 400 fifo` is **mathematically infeasible** (1200 ms real interval > 600 ms deadline: coder 2 takes the dongles at 600 while coder 1 hits its deadline and burns out at ~601), while `2 1300 200 200 200 10 400 fifo` completes cleanly.

---

## 5. Thread Synchronization Mechanisms

### Primitives & Synchronization Matrix

| Primitive Type | Variable Name | Scope & Functionality |
| :--- | :--- | :--- |
| `pthread_mutex_t` | `dongle_mutex[N]` | Protects individual USB dongle state (available vs in-use). |
| `pthread_mutex_t` | `log_mutex` | Serializes stdout log printing across all concurrent threads. |
| `pthread_mutex_t` | `state_mutex` | Guards shared coder data (compilation count, burnout flags). |
| `pthread_cond_t` | `dongle_cond[N]` | Signals waiting coders when a specific dongle becomes available. |
| `pthread_cond_t` | `cooldown_cond` | Signals waiting threads when dongle cooldown expires. |

### Prevention of Race Conditions
- **State Isolation**: Reading and writing `last_compile_start` occurs inside critical sections protected by `state_mutex`. The monitor thread acquires `state_mutex` before inspecting timestamps, preventing data races during deadline evaluation.
- **Graceful Simulation Shutdown**: When burnout or target completion occurs, `simulation_ended` is set to `1` under `state_mutex`. All sleeping threads waking from `pthread_cond_wait()` check `simulation_ended` and exit cleanly, preventing invalid memory access.

---

## 6. Performance & Theoretical Limits (Burnout Analysis)

Understanding parameter feasibility is critical to predicting whether a simulation run will succeed or burn out.

### The Burnout Equation
For $N$ coders and $N$ dongles where each compilation requires 2 dongles, the maximum number of simultaneous compilations is:
$$C_{\text{max}} = \left\lfloor \frac{N}{2} \right\rfloor$$

For an odd number of coders ($N = 3$), $C_{\text{max}} = 1$. Only **one coder** can compile at any given moment.

A single compilation cycle per coder takes:
$$T_{\text{cycle}} = T_{\text{compile}} + T_{\text{cooldown}} + T_{\text{debug}} + T_{\text{refactor}}$$

When $N=3$ and $C_{\text{max}}=1$, Coder 1 compiles for $T_{\text{compile}}$. Meanwhile, Coder 2 and Coder 3 wait. Coder 3 must wait through Coder 1's compilation ($T_{\text{compile}}$) and Coder 2's compilation ($T_{\text{compile}}$) before starting.

Therefore, the minimum required `time_to_burnout` to avoid mathematical burnout is:
$$T_{\text{burnout}} > (N - 1) \times T_{\text{compile}} + (N - 2) \times T_{\text{cooldown}}$$

### Mathematical Feasibility Benchmarks

| Parameters (`N T_burn T_comp T_dbg T_ref N_req T_cool Sched`) | Feasible? | Mathematical Explanation |
| :--- | :--- | :--- |
| `3 500 500 200 200 7 1 fifo` | **NO (Burnout)** | $T_{\text{burn}}=500 \le T_{\text{comp}}=500$. Coders 2 & 3 reach 500 ms wait at $t=500$ ms. |
| `3 499 500 200 200 7 1 fifo` | **NO (Burnout)** | $T_{\text{burn}}=499 < T_{\text{comp}}=500$. Burnout occurs before 1st compile finishes. |
| `3 500 490 200 200 7 1 fifo` | **NO (Burnout)** | Coder 1 finishes at 490 ms. Coder 2 starts. Coder 3 waits past 500 ms limit. |
| `3 1500 490 200 200 7 1 fifo` | **YES (Passes)** | $T_{\text{burn}}=1500 > 2 \times 490 + 1 = 981$ ms. All coders complete 7 compiles. |
| `4 800 200 200 200 7 1 fifo` | **YES (Passes)** | $N=4 \implies C_{\text{max}}=2$. Two coders compile in parallel; wait times drop. |

---

## 7. Challenges Faced & Technical Solutions

### 1. Atomic Dual-Dongle Acquisition
*Challenge*: Locking the left dongle and then blocking on the right dongle while holding the left causes deadlocks when adjacent coders attempt mirror acquisitions.
*Solution*: Implemented an address-sorted acquisition rule. Threads always lock the lower-indexed dongle first. If the second dongle is unavailable, the thread releases the first, enqueues in the arbitration Min-Heap, and waits on `pthread_cond_wait()`.

### 2. Deterministic EDF Tie-Breaking
*Challenge*: Equal burnout deadlines ($D_i = D_j$) caused non-deterministic heap ordering and lock flickering during evaluation tests.
*Solution*: Extended the custom Min-Heap comparison function `heap_compare()`. If $D_i == D_j$, the heap falls back to comparing coder IDs ($i < j$). This guarantees absolute determinism in priority resolution.

### 3. Sub-10 ms Burnout Log Precision
*Challenge*: Standard POSIX `usleep(10000)` can overshoot due to OS kernel scheduling granularity, exceeding the 10 ms burnout log requirement.
*Solution*: The monitor thread utilizes high-resolution microsecond delta tracking via `gettimeofday()`. Polling at 1 ms intervals ($1000$ µs) keeps burnout detection latency strictly below 3 ms in practice.

---

## 8. Testing Strategy

The codebase was validated using automated test scripts, static analysis, and memory/thread checking tools.

### Automated Test Commands

```bash
# Test 1: Standard feasible FIFO simulation (3 coders, 7 compiles)
./codexion 3 1500 490 200 200 7 1 fifo

# Test 2: Standard feasible EDF simulation (4 coders, 10 compiles)
./codexion 4 1200 300 150 150 10 2 edf

# Test 3: Unavoidable burnout verification (Must log burnout within 10ms)
./codexion 3 500 500 200 200 7 1 fifo

# Test 4: Single coder edge case (1 coder, 1 dongle -> compiles with its unique dongle)
./codexion 1 800 200 200 200 5 1 fifo
```

### Memory & ThreadSanitizer Verification

```bash
# Check for memory leaks and invalid accesses
valgrind --leak-check=full --show-leak-kinds=all ./codexion 3 1500 490 200 200 7 1 fifo

# Check for data races and thread synchronization bugs (Helgrind)
valgrind --tool=helgrind ./codexion 4 1200 300 150 150 10 2 edf

# Compile with Clang ThreadSanitizer
cc -Wall -Wextra -Werror -pthread -fsanitize=thread *.c -o codexion_tsan
./codexion_tsan 3 1500 490 200 200 7 1 fifo
```

---

## 9. Example Usage & Output Logs

### Execution Example 1: Feasible Simulation Run
```bash
$ ./codexion 3 1500 400 100 100 2 1 fifo
0 1 has taken a dongle
0 1 has taken a dongle
0 1 is compiling
401 1 is debugging
501 1 is refactoring
502 2 has taken a dongle
502 2 has taken a dongle
502 2 is compiling
903 2 is debugging
1003 2 is refactoring
1004 3 has taken a dongle
1004 3 has taken a dongle
1004 3 is compiling
1405 3 is debugging
1505 3 is refactoring
```

### Execution Example 2: Burnout Log Trigger
```bash
$ ./codexion 3 500 500 200 200 7 1 fifo
0 1 has taken a dongle
1 1 has taken a dongle
1 1 is compiling
501 2 burned out
```

---

## 10. Resources & AI Usage Disclosure

### Technical References
- **POSIX Threads Programming**: IEEE Std 1003.1c-1995 & [LLNL POSIX Threads Tutorial](https://hpc-tutorials.llnl.gov/posix/).
- **The Dining Philosophers Problem**: Dijkstra, E. W. (1965). *Hierarchical ordering of sequential processes*.
- **Earliest Deadline First Scheduling**: Liu, C. L., & Layland, J. W. (1973). *Scheduling Algorithms for Multiprogramming in a Hard-Real-Time Environment*. Journal of the ACM.
- **Coffman Conditions for Deadlock**: Coffman, E. G., Elphick, M., & Shoshani, A. (1971). *System Deadlocks*. ACM Computing Surveys.

### AI Usage Disclosure
In strict accordance with Chapter II and Chapter VIII of the 42 subject guidelines, AI tools (Gemini / Claude) were utilized as a collaborative learning partner during development for specific non-grade-delegated tasks:
1. **Parser Logic Verification**: Designing test cases to validate custom numeric parser boundary checks (`INT_MAX`, non-digit detection).
2. **Min-Heap Algorithm Design**: Formulating the deterministic tie-breaker comparison logic for EDF priority queues.
3. **Burnout Mathematical Modeling**: Calculating theoretical lower bounds for `time_to_burnout` feasibility across odd and even coder counts.
4. **Documentation Structure**: Formatting the `README.md` layout to conform to 42 Chapter VII specification standards.

All AI-assisted logic and structural recommendations were manually audited, rewritten, peer-reviewed, and verified against Valgrind and ThreadSanitizer by the author.
