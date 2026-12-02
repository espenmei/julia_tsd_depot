using Pkg
using Pkg.Artifacts
using Base.BinaryPlatforms

check_only = ARGS == ["--check"]
isempty(ARGS) || check_only || error("Usage: julia --project=greml_gpu prefetch_cuda_artifacts.jl [--check]")

platform = Platform("x86_64", "linux"; libc="glibc", cuda="12.8")
dependencies = Pkg.dependencies()
for (package, artifact) in (("CUDA_Runtime_jll", "CUDA_Runtime"),
                            ("CUDA_Compiler_jll", "CUDA_Compiler"))
    matches = [(id, info) for (id, info) in dependencies if info.name == package]
    length(matches) == 1 || error("Expected one $package dependency, found $(length(matches))")
    id, info = only(matches)
    prefs = Base.get_preferences(id)
    get(prefs, "version", nothing) == platform["cuda"] &&
        get(prefs, "local", nothing) in (false, "false") ||
        error("Expected $package to select the CUDA $(platform["cuda"]) artifact, got $prefs")
    source = info.source
    isnothing(source) && error("Package source not available for $package")
    artifacts_file = joinpath(source, "Artifacts.toml")
    metadata = artifact_meta(artifact, artifacts_file; platform)
    isnothing(metadata) && error("No Linux x86_64 CUDA 12.8 artifact for $package")
    println("$artifact: ", metadata["git-tree-sha1"])
    if !check_only
        ensure_artifact_installed(artifact, metadata, artifacts_file; platform)
    end
    artifact_exists(Base.SHA1(metadata["git-tree-sha1"])) ||
        error("Missing $artifact in $(DEPOT_PATH)")
end
println(check_only ? "Both CUDA artifacts are installed; no downloads performed." :
                     "CUDA 12.8 runtime and compiler artifacts installed.")
