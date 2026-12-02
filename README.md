# Julia offline depot for Colossus / TSD

The [build workflow](.github/workflows/build-depot.yml) builds a **Linux x86_64**
depot with Julia 1.12.2 (the Colossus module). Windows needs its own native
depot; do not copy compiled caches or binary artifacts between platforms.

## Build a release

The build inputs are the root [CPU lock](Manifest.toml) and the separate
[GPU lock](greml_gpu/Manifest.toml). Update dependencies intentionally with Julia
Pkg in the appropriate project, review the project and manifest changes, and
commit them together. The release build instantiates these locks; it must not
re-add packages, follow the latest git revision, or resolve new versions.

Push changes to the build inputs or use **Run workflow** in GitHub Actions.
The workflow precompiles for `JULIA_CPU_TARGET=generic`, not the runner's native
CPU. The [GPU project](greml_gpu/Project.toml) declares both CUDA JLLs directly;
its preferences select the runtime and compiler artifacts for CUDA 12.8 even
on a driverless builder. The build downloads both artifacts, archives the depot
with Linux symlinks intact, and checks a fresh extraction using only that depot.
This is not a GPU execution test.

The depot contains `build-info/release.txt` (builder commit, Julia version,
platform, CPU target and SHA-256 hashes of the environment files), both build
manifests (including package tree hashes), and the installed artifact inventory.
Compare each application's locked source trees against this release. Path
dependencies, notably PeerGREML's patched `vendor/SnpArrays`, must travel
with the application. The registered SnpArrays in the builder is not that fork.

For a **Windows** depot, start with a new directory on a Windows build machine
and instantiate the same locks natively. Set the depot *before* starting Julia;
do not update the live depot in place. From this builder checkout:

```powershell
$env:JULIA_DEPOT_PATH = "C:\depots\greml-new"
$env:JULIA_LOAD_PATH = "@;@stdlib"
$env:JULIA_CPU_TARGET = "generic"
foreach ($project in ".", "greml_gpu") {
    julia --startup-file=no --project=$project -e 'using Pkg; Pkg.instantiate(); Pkg.precompile()'
    if ($LASTEXITCODE -ne 0) { throw "Depot build failed for $project" }
}
```

In a new shell, set only this depot, `JULIA_LOAD_PATH=@;@stdlib` and
`JULIA_PKG_OFFLINE=true`, then run the application's CPU smoke test before
replacing the deployed Windows depot. The Linux GPU artifact check below is
specific to the TSD build.

## Transfer and check

Download the `offline_depot_linux` Actions artifact (retained for 14 days).
The browser downloads an outer zip; the file **inside** it is
`offline_depot_linux.tar.gz`. Transfer the tarball to TSD and extract it **on
Linux into a new directory**, not on top of a previous release:

```bash
mkdir offline_depot_release
tar -xzf offline_depot_linux.tar.gz -C offline_depot_release
export JULIA_DEPOT_PATH="$(realpath offline_depot_release)"
export JULIA_LOAD_PATH='@:@stdlib'
export JULIA_PKG_OFFLINE=true
cat "$JULIA_DEPOT_PATH/build-info/release.txt"
```

Load the matching Julia module and, from the transferred PeerGREML package, run:

```bash
bash tsd/setup_cpu.sh "$JULIA_DEPOT_PATH"
sbatch tsd/run_social_gpu.sbatch
```

The CPU setup instantiates offline, verifies the vendored fork, and fits a
small simulated model. On `accel`, the GPU job must see runtime 12.8, load the
extension, and pass the GPU product and fit checks. Inspect Slurm stdout and
stderr for CPU-feature warnings as well as failures. Do not select a runtime
by rewriting project preferences from each batch job.

Applications outside the package (including the TSD pipeline or any retained
v1 scripts) need their own offline smoke checks before switching production
jobs to this release. Test under a clean account without a personal fallback
depot; a successful fit using another account's packages is not a release test.
