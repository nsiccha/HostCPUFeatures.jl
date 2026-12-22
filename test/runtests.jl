using HostCPUFeatures
using Test

function test_child(cmd)
  output = IOBuffer()
  process = run(pipeline(ignorestatus(cmd); stdout = output, stderr = output))
  log = String(take!(output))
  println("Child command: ", Cmd(cmd.exec))
  print(log)
  println("Child exit=", process.exitcode, " signal=", process.termsignal)
  @test process.exitcode == 0
  @test process.termsignal == 0
  @test !occursin(r"(?im)warning|error|runtime invalidation|overwrit|__precompile__\(false\)", log)
  return log
end

@testset "HostCPUFeatures.jl" begin

  println("vector_width.jl")
  @time @testset "vector_width.jl" begin
    for T ∈ (Float32,Float64)
      @test @inferred(HostCPUFeatures.pick_vector_width(T)) * @inferred(HostCPUFeatures.static_sizeof(T)) === @inferred(HostCPUFeatures.register_size(T)) === @inferred(HostCPUFeatures.register_size())
    end
    for T ∈ (Int8,Int16,Int32,Int64,UInt8,UInt16,UInt32,UInt64)
      @test @inferred(HostCPUFeatures.pick_vector_width(T)) * @inferred(HostCPUFeatures.static_sizeof(T)) === @inferred(HostCPUFeatures.register_size(T)) === @inferred(HostCPUFeatures.simd_integer_register_size())
    end
    @test HostCPUFeatures.static_sizeof(BigFloat) === HostCPUFeatures.static_sizeof(Int)
    @test HostCPUFeatures.static_sizeof(Float32) === HostCPUFeatures.static_sizeof(Int32) === HostCPUFeatures.StaticInt(4)

    @test @inferred(HostCPUFeatures.pick_vector_width(Float64, Int32, Float64, Float32, Float64)) * HostCPUFeatures.static_sizeof(Float64) === @inferred(HostCPUFeatures.register_size())
    @test @inferred(HostCPUFeatures.pick_vector_width(Float64, Int32)) * HostCPUFeatures.static_sizeof(Float64) === @inferred(HostCPUFeatures.register_size())

    @test @inferred(HostCPUFeatures.pick_vector_width(Float32, Float32)) * HostCPUFeatures.static_sizeof(Float32) === @inferred(HostCPUFeatures.register_size())
    @test @inferred(HostCPUFeatures.pick_vector_width(Float32, Int32)) * HostCPUFeatures.static_sizeof(Float32) === @inferred(HostCPUFeatures.simd_integer_register_size())

    FTypes = (Float32, Float64)
    Wv = ntuple(i -> @inferred(HostCPUFeatures.register_size()) >> (i+1), Val(2))
    for (T, N) in zip(FTypes, Wv)
      W = @inferred(HostCPUFeatures.pick_vector_width(T))
      # @test Vec{Int(W),T} == HostCPUFeatures.pick_vector(W, T) == HostCPUFeatures.pick_vector(T)
      @test W == @inferred(HostCPUFeatures.pick_vector_width(W, T))
      @test W === @inferred(HostCPUFeatures.pick_vector_width(W, T)) == @inferred(HostCPUFeatures.pick_vector_width(T))
      while true
        W >>= HostCPUFeatures.One()
        W == 0 && break
        W2, Wshift2 = @inferred(HostCPUFeatures.pick_vector_width_shift(W, T))
        @test W2 == HostCPUFeatures.One() << Wshift2 == @inferred(HostCPUFeatures.pick_vector_width(W, T)) == HostCPUFeatures.pick_vector_width(Val(Int(W)),T)  == W
        @test HostCPUFeatures.StaticInt(W) === HostCPUFeatures.pick_vector_width(Val(Int(W)), T) === HostCPUFeatures.pick_vector_width(W, T)
        for n in W+1:2W
          W3, Wshift3 = HostCPUFeatures.pick_vector_width_shift(HostCPUFeatures.StaticInt(n), T)
          @test W2 << 1 == W3 == 1 << (Wshift2+1) == 1 << Wshift3 == HostCPUFeatures.pick_vector_width(HostCPUFeatures.StaticInt(n), T) == HostCPUFeatures.pick_vector_width(Val(n),T) == W << 1
          # @test HostCPUFeatures.pick_vector(W, T) == HostCPUFeatures.pick_vector(W, T) == Vec{Int(W),T}
        end
      end
    end
    @test HostCPUFeatures.pick_vector_width(Float16) === HostCPUFeatures.pick_vector_width(Float32)
    # @test HostCPUFeatures.nextpow2(0) == 1

    @test HostCPUFeatures.unwrap(HostCPUFeatures.static(2)) === 2
    @test HostCPUFeatures.unwrap(HostCPUFeatures.static(1.2)) === 1.2
    @test HostCPUFeatures.unwrap(HostCPUFeatures.static(:a)) === :a
  end

  if Sys.ARCH === :x86_64
    @time @testset "cpu_target feature sets" begin
      @test HostCPUFeatures.spec_features("clone_all") === nothing
      @test :x86_64_avx512f ∈ HostCPUFeatures.spec_features("skylake-avx512")
      @test :x86_64_avx512vl ∈ HostCPUFeatures.spec_features("skylake-avx512")
      @test :x86_64_avx512ifma ∉ HostCPUFeatures.spec_features("skylake-avx512")
      @test :x86_64_avx512ifma ∈ HostCPUFeatures.spec_features("sapphirerapids")
      @test :x86_64_avx512bw ∉ HostCPUFeatures.spec_features("knl")
      @test :x86_64_avx512f ∈ HostCPUFeatures.spec_features("znver4")
      @test :x86_64_avx512f ∉ HostCPUFeatures.spec_features("znver2")
      @test :x86_64_avx512f ∈ HostCPUFeatures.spec_features("x86-64-v4")
      @test :x86_64_avx512f ∉ HostCPUFeatures.spec_features("x86-64-v3")
      @test :x86_64_avx ∉ HostCPUFeatures.spec_features("generic")
      @test :x86_64_avx ∈ HostCPUFeatures.spec_features("sandybridge")
      @test :x86_64_avx2 ∉ HostCPUFeatures.spec_features("sandybridge")
      # named CPUs report nothing that Julia's own target tables rule out
      @test Symbol("x86_64_sse4.1") ∉ HostCPUFeatures.spec_features("amdfam10")
      @test Symbol("x86_64_sse4.1") ∈ HostCPUFeatures.spec_features("penryn")
      @test :x86_64_aes ∉ HostCPUFeatures.spec_features("haswell")
      @test :x86_64_cx16 ∉ HostCPUFeatures.spec_features("x86-64")
      @test all(cpu -> :x86_64_aes ∈ HostCPUFeatures.spec_features(cpu), ("skylake", "knl", "bdver4", "znver1"))
      @test :x86_64_avxvnni ∈ HostCPUFeatures.spec_features("meteorlake")
      # per-spec feature modifiers
      @test :x86_64_rdrnd ∉ HostCPUFeatures.spec_features("haswell,-rdrnd")
      @test :x86_64_rdrnd ∈ HostCPUFeatures.spec_features("haswell")
      @test :x86_64_avx512f ∈ HostCPUFeatures.spec_features("haswell,+avx512f")
    end

    @time @testset "cpu_target intersection" begin
      tf = HostCPUFeatures.target_features
      # a feature missing from any clone spec can never be reported
      @test :x86_64_avx512f ∉ tf("skylake-avx512;generic")
      @test :x86_64_avx512f ∉ tf("generic;skylake-avx512")
      @test :x86_64_avx ∉ tf("generic;sandybridge,-xsaveopt,clone_all;haswell,-rdrnd,base(1)")
      # `native` in a spec means the host
      @test tf("native") == HostCPUFeatures.host_features()
      @test tf("native;generic") == tf("generic")
      @test tf("generic;native") == tf("generic")
      @test :x86_64_avx2 ∉ tf("native,-avx2")
      # generated code must also run in the current session
      @test tf("sapphirerapids") ⊆ HostCPUFeatures.host_features()
    end

    @time @testset "cpu_target package precompilation" begin
      # Each child forces a package-cache build, then loads that cache. A plain
      # `using` can hide a precompile failure by falling back to source loading.
      targets = unique([
        unsafe_string(Base.JLOptions().cpu_target), "native", "znver3", "generic",
        "generic,+avx,+avx2,+bmi2,+fma", "znver3,-avx2,-bmi2,-fma", "native,-avx2",
      ])
      for target in targets
        @testset "$target" begin
          script = joinpath(@__DIR__, "target_precompile.jl")
          cmd = `$(Base.julia_cmd()) --startup-file=no --project=$(Base.active_project()) -C $target $script`
          log = test_child(addenv(cmd, "JULIA_CPU_TARGET" => target))
          @test occursin("package cache and target OK", log)
        end
      end
    end

    @time @testset "runtime cpu_target change" begin
      # Preferences are read from every environment in the load path.
      mktempdir() do dir
        write(joinpath(dir, "Project.toml"), """
        [deps]
        HostCPUFeatures = "3e5b6fbb-0976-4d2c-9146-d79de83f2fb0"

        [preferences.HostCPUFeatures]
        allow_runtime_invalidation = true
        """)
        script = joinpath(@__DIR__, "target_runtime.jl")
        cmd = `$(Base.julia_cmd()) --startup-file=no --project=$(Base.active_project()) -C native $script`
        log = test_child(addenv(cmd, "JULIA_LOAD_PATH" => join(("@", dir, "@stdlib"), Sys.iswindows() ? ';' : ':')))
        @test occursin("runtime target OK", log)
      end
    end

    @time @testset "non-native cpu_target image build" begin
      # "skylake-avx512;generic" puts an AVX-512 spec first: reporting host or
      # first-spec features would emit AVX-512 IR that the `generic` clone
      # cannot instruction-select (`LLVM ERROR: Cannot select: X86ISD::RCP14`,
      # JuliaSIMD/VectorizationBase.jl#131).
      # An incremental image compiles the new definitions for both targets
      # while reusing Julia's existing system image.
      mktempdir() do dir
        script = joinpath(dir, "build.jl")
        obj = joinpath(dir, "img.o")
        write(script, """
        module CPUImageFixture
        Base.reinit_stdio()
        using HostCPUFeatures, Static
        @assert !HostCPUFeatures.allow_eval
        @assert HostCPUFeatures.freeze_cpu_target
        const VT = NTuple{8,Core.VecElement{Float64}}
        # The pattern VectorizationBase uses: emit the AVX-512 intrinsic iff
        # has_feature reports it. If it leaked into this build, instruction
        # selection aborts the image build / the call below.
        if has_feature(Val(:x86_64_avx512f)) === True()
          const RCP14 = ("declare <8 x double> @llvm.x86.avx512.rcp14.pd.512(<8 x double>, <8 x double>, i8) nounwind readnone\\ndefine <8 x double> @entry(<8 x double> %0) alwaysinline {\\n  %res = call <8 x double> @llvm.x86.avx512.rcp14.pd.512(<8 x double> %0, <8 x double> zeroinitializer, i8 -1)\\n  ret <8 x double> %res\\n}\\n", "entry")
          @eval rcp(v::VT) = \$(Expr(:call, GlobalRef(Base, :llvmcall), RCP14, VT, Tuple{VT}, :v))
        else
          @eval rcp(v::VT) = v
        end
        rcp(ntuple(_ -> Core.VecElement(1.5), Val(8)))
        @assert has_feature(Val(:x86_64_avx512f)) === False()
        println("image build OK")
        end
        """)
        exe = Base.julia_cmd().exec[1]
        img = unsafe_string(Base.JLOptions().image_file)
        # Use the same initialization as Julia's package-cache writer, including
        # its tracking of newly inferred code for incremental image generation.
        setup = """
        Base.include_package_for_output(
          Base.PkgId("CPUImageFixture"), ARGS[1],
          $(repr(DEPOT_PATH)), $(repr(Base.DL_LOAD_PATH)),
          [$(repr(Base.active_project())), "@stdlib"],
          Pair{Base.PkgId,UInt128}[], nothing)
        """
        cmd = `$exe --startup-file=no --sysimage=$img --output-incremental=yes --output-o=$obj -C skylake-avx512\;generic -e $setup $script`
        log = test_child(addenv(cmd, "JULIA_CPU_TARGET" => "skylake-avx512;generic"))
        @test occursin("image build OK", log)
        @test isfile(obj)
        @test isfile(obj) && filesize(obj) > 0
      end
    end
  end

end
