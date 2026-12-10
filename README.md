# Run a local LLM with Ollama and Pi on Renku

This project runs a large language model **inside your Renku session**, with
[Ollama](https://ollama.com), and uses it from the **Pi coding agent**, which
Renku installs for you. No external API key is needed, and no code or data
leaves the session.

Use it as a ready-made setup for a course or a workshop, or as a reference
for adding a local model to your own Renku project.

Renku project (also a template):
https://renkulab.io/p/renku-team/ollama-reference-project

| | |
|---|---|
| Python | **3.12** (pinned in `environment.yml`) |
| Ollama | 0.40.21 from conda-forge, **CUDA 12.9 build** (also runs on CPU); `start-ollama.sh` prints the build |
| Pi | 1.8.0, installed by Renku's coding-agent support (`project.toml`) |
| Default model | `qwen3:8b` (GPU), `qwen3:0.6b` to check the setup on CPU |

## Quick start

1. **Launch** a session from the launcher **"Ollama + Pi (GPU)"**.
   For a quick check without a GPU, use **"Ollama + Pi (CPU, small models / testing only)"**.
2. **Ollama is already running.** The session starts it at start-up. To check:

   ```bash
   start-ollama.sh
   ```

   It starts the server if needed, waits until it answers, and lists the models.
3. **Start Pi** in a terminal, in the folder you want to work in:

   ```bash
   pi                                          # GPU launcher: qwen3:8b
   pi --provider ollama --model qwen3:0.6b     # CPU launcher, connection check only
   ```

   Inside Pi, `/model` lists the Ollama models.

If a model is missing, pull it (this needs a writable models folder, see below):

```bash
start-ollama.sh qwen3:8b
```

## What is in this project

| File | What it does |
|---|---|
| `environment.yml` | Conda environment, conda-forge only: Python 3.12, `ollama` (CUDA build), `ollama-python` |
| `project.toml` | Asks Renku to install Pi 1.8.0 (`BP_RENKU_AI_AGENTS`) |
| `pi-config/models.json` | Connects Pi to Ollama at `http://localhost:11434/v1` |
| `pi-config/settings.json` | Makes Ollama and `qwen3:8b` Pi's default |
| `init.d/10-start-ollama.sh` | Starts `ollama serve` in the background at every session start, and puts `scripts/` on `PATH` |
| `init.d/20-pi-config.sh` | Copies `pi-config/` into Pi's configuration folder at session start |
| `scripts/start-ollama.sh` | Checks, starts or restarts the server, and pulls a model; on `PATH` in sessions as `start-ollama.sh` |

At session start, `init.d/20-pi-config.sh` copies the files of `pi-config/`
into Pi's configuration folder, **only if they are not there yet**: changes
you make in a session are kept. To get the repository's version back, delete
the file in `$PI_CODING_AGENT_DIR` and restart the session.

(Renku can copy a `.pi/` folder itself, but in builder 0.12.4 the build fails
when `.pi/settings.json` lists no `packages`, so this project uses its own
script.)

## Environment variables and where data is kept

Renku mounts the session's working directory at `/home/renku/work`
(`$RENKU_MOUNT_DIR`). It is kept while the session runs or is paused, and
**deleted when the session is shut down**.

| Variable | Set by | Value | Kept after shutdown? |
|---|---|---|---|
| `OLLAMA_MODELS` | launcher | `/home/renku/work/ollama-models` (Polybox, read-only) | yes, on Polybox |
| `OLLAMA_NOPRUNE` | launcher | `1`: Ollama does not try to clean up the models folder at start-up | |
| `OLLAMA_CONTEXT_LENGTH` | launcher | `32768` (GPU), `8192` (CPU) | |
| `PI_CODING_AGENT_DIR` | launcher | `/home/renku/work/.pi/agent`: Pi's settings, models and conversation history | **no** |
| `OLLAMA_LOG` | optional | Server log, `/tmp/ollama.log` by default | no |

The server only listens on `127.0.0.1:11434`, inside your own session.

### Choosing where models live

An 8B model is about 5 GB. Downloading it at every session start is slow, so
this project keeps models on [Polybox](https://polybox.ethz.ch) and mounts
them in every session with two data connectors:

| Data connector | Mounted at | Access | Who |
|---|---|---|---|
| Ollama models (read-only) | `ollama-models` | read-only, public link | everyone |
| Ollama models (read/write) | `ollama-models-rw` | read/write, private | instructors, project members |

Both point at the same Polybox folder. Ollama uses **one** models folder per
server, set by `OLLAMA_MODELS`. Participants use the read-only copy and can
run every model in it, but cannot pull new ones.

**Instructors: adding a model.** Restart the server on the writable mount and pull:

```bash
OLLAMA_MODELS=/home/renku/work/ollama-models-rw start-ollama.sh --restart qwen3:8b
```

If pulling directly onto Polybox is slow or fails, pull into the local folder
and copy the result:

```bash
OLLAMA_MODELS=/home/renku/work/ollama-models-local start-ollama.sh --restart qwen3:8b
cp -r /home/renku/work/ollama-models-local/. /home/renku/work/ollama-models-rw/
```

A models folder pulled on a laptop works too: Ollama's folder layout is the
same on every platform, so you can upload it with the Polybox client.

**Your own project, without Polybox.** If `OLLAMA_MODELS` points at a folder
that does not exist, the scripts fall back to `/home/renku/work/ollama-models-local`,
which is writable but deleted when the session shuts down.

### The speed trade-off

| Storage | Speed | Kept after shutdown | Shared |
|---|---|---|---|
| Session folder (`/home/renku/work/...`) | fast, local disk | no | no |
| Data connector (Polybox, S3, ...) | network: loading a 5 GB model takes longer | yes | yes |

Ollama reads a model from disk when it first loads it, then keeps it in
memory (5 minutes after the last request by default). Network storage
therefore slows down the **first** answer, not the following ones.

### Courses: one folder per user

Do **not** point `PI_CODING_AGENT_DIR` at a shared, writable folder. Pi
keeps each user's conversation history, settings and any credentials there;
on a shared folder, participants would read and overwrite each other's files.

The safe default, used here, is `/home/renku/work/.pi/agent`: every
participant's session has its own working directory. The price is that Pi's
history is lost when the session shuts down. Pause the session instead of
shutting it down to keep it.

Models are different: they are read-only for participants, so sharing one
folder is safe.

## Choosing a model

Pi edits files by calling tools, so the model **must support tool calls**.
Small models often answer in text instead of calling a tool.

| Model | Size | Use | Hardware |
|---|---|---|---|
| `qwen3:8b` | 5.2 GB | default for coding with Pi | GPU |
| `qwen3:0.6b` | 0.5 GB | checking that Ollama and Pi are connected; too small to edit files reliably | CPU, 4 GB RAM |
| `gpt-oss:20b` | 13.8 GB | stronger, if the GPU has 20 GB or more | GPU |

Tested in December 2026 with Pi 1.8.0 and Ollama 0.40.21, on the task "fix
the bug in this file":

- `qwen3:8b` fixed it.
- `qwen3:0.6b` reported success but broke the file.
- `qwen2.5-coder:7b` and `qwen2.5-coder:0.5b` printed the tool call as text
  and changed nothing, even though `qwen2.5-coder` is the example in Pi's
  documentation.

On a CPU, an 8B model needs about 8 GB of RAM and took about 9 minutes for
that one-line fix; use it only on a GPU. Larger models (14B or more) give better
results if the GPU has enough memory: about 1 GB of GPU memory per billion
parameters for 4-bit models, plus room for the context.

To add a model to Pi, pull it with Ollama, then add an entry to
`pi-config/models.json` (and to `$PI_CODING_AGENT_DIR/models.json` in a running session) with the exact name shown by `ollama list`.

**GPU launchers** use a GPU resource class from **your private resource pool**:
a pool for your course, hackathon, research group or research project. Ask
your Renku administrator if you do not have one.

## Known limitations

- **Pi's history is lost at shutdown.** It is in the session folder; pause the session to keep it.
- **Participants cannot pull models.** The shared models folder is read-only for them.
- **Repository changes to `pi-config/` do not reach a running or paused session**, because existing files are kept. Delete the file or start a new session.
- **The CUDA build needs an NVIDIA driver for CUDA 12.9 or later** (driver version 575 or newer). With an older driver, Ollama runs on CPU.
- **Context size.** Pi's instructions and tools take several thousand tokens. Below about 8000 tokens of context, Pi fails or forgets the task.
- **The image is large** (about 1 GB for Ollama), so the first build takes several minutes.

## Troubleshooting

**`Connection refused` or Pi says the provider is unavailable.**
The server is not running. Run `start-ollama.sh` and read `/tmp/ollama.log`.

**The model is not listed in Pi's `/model`.**
- The model must be listed in `$PI_CODING_AGENT_DIR/models.json`, with exactly the name shown by `ollama list`.
- It must also be pulled: `ollama list`.
- Open `/model` again: it reloads `models.json`.

**Pi answers in text but does not edit files.**
The model does not call tools reliably. Use `qwen3:8b` or larger (see the table above).

**Ollama runs on CPU on a GPU launcher.**
1. Check which Ollama build is installed. `start-ollama.sh` prints
   it, or run:

   ```bash
   ls "$(dirname "$(command -v ollama)")/../conda-meta" | grep '^ollama-'
   ```

   The build must start with `cuda_129` (e.g. `ollama-0.40.21-cuda_129h63bc95c_0`).
   If it starts with `cpu_`, the environment was solved without the pin in
   `environment.yml`: rebuild the launcher. (`conda list ollama` gives the
   same answer on your own machine, but the `conda` command is not
   installed in Renku images.)
2. `nvidia-smi`: a GPU must be listed, and the driver's "CUDA Version" must
   be 12.9 or higher.
3. `grep "inference compute" /tmp/ollama.log` shows what Ollama found.

**`no space left on device` or `disk quota exceeded`.**
- Pulling into the session folder fills the session disk.
- Check with `df -h /home/renku/work` and `du -sh /home/renku/work/ollama-models*`.
- Remove models with `ollama rm <model>`, or ask for a launcher with more disk.
- On Polybox, the space is your Polybox quota.

**`read-only file system` when pulling.**
You are on the shared, read-only models folder. See "Choosing where models live".

## Use this project for your own course or group

Copying the Renku project gives you its launchers and its link to this
repository, but **not a working setup**. You need your own GPUs and your
own models folder.

1. **Copy the project** in Renku ("Copy project", or create from template).
2. **Choose your resource classes.** The launchers use classes from the SDSC
   private pool, which you probably cannot use. Edit each launcher and choose:
   - for "Ollama + Pi (GPU)": a GPU class from your private resource pool
     (for a course, hackathon, research group or research project), with
     at least 12 GB of GPU memory for `qwen3:8b` with the default context;
   - for the CPU launcher: any class with 4 GB of memory.

   For a class, make sure the pool has one GPU per participant working at
   the same time.
3. **Create your own models folder**, for example on Polybox, with two
   share links: one read-only (public link) and one with write access.
   Better than a password link: share the folder with each instructor's
   own Polybox account.
4. **Replace the data connectors.** Remove the copied ones from your project,
   then add two of your own with exactly these mount points:

   | Connector | Mount point | Access | Visibility |
   |---|---|---|---|
   | your read-only link | `ollama-models` | read-only | public |
   | your write link | `ollama-models-rw` | read/write | private |

   The launchers expect these paths (`OLLAMA_MODELS=/home/renku/work/ollama-models`).
5. **Fill the folder** from a GPU session, once, as described in
   "Instructors: adding a model" above.
6. **Test** before the course: launch as a participant (an account that is
   not a project member), run `pi`, and ask it to fix a small bug.

**Changing the configuration** (other models, Pi settings, extra Python
packages) needs your own copy of this repository:

1. Fork it.
2. In the Renku project, replace the repository with your fork.
3. Edit each launcher's environment to build from your fork, and rebuild.

**Versions.** The launchers build from a release tag (for example `v1.0.0`),
not from `main`, so a change here does not alter your sessions until you
choose a newer tag and rebuild.

**Load on shared storage.** Many sessions loading the same 5 GB model at once
from one share has not been tested. If loading is too slow, let each
participant pull the model into their own session:

```bash
OLLAMA_MODELS=/home/renku/work/ollama-models-local start-ollama.sh --restart qwen3:8b
```

This needs about 10 GB of session disk and a few minutes per session. For a
whole class, set `OLLAMA_MODELS` to that path in the launcher instead.

## Licence

Apache-2.0, see [LICENSE](LICENSE). Models you download have their own licences.
