function feature_string()
    llvmlib_path = VERSION ≥ v"1.6.0-DEV.1429" ? Base.libllvm_path() : only(filter(lib->occursin(r"LLVM\b", basename(lib)), Libdl.dllist()))
    libllvm = Libdl.dlopen(llvmlib_path)
    gethostcpufeatures = Libdl.dlsym(libllvm, :LLVMGetHostCPUFeatures)
    features_cstring = ccall(gethostcpufeatures, Cstring, ())
    features = filter(ext -> (ext ≠ "" && (m = match(r"\d", ext); isnothing(m) ? true : m.offset != 2)), split(unsafe_string(features_cstring), ','))
    features, features_cstring
end

# The enabled features. `has_feature` is `False()` for anything else.
const FEATURE_SET = Set{Symbol}()

archstr() = Sys.ARCH === :i686 ? "x86_64_" : string(Sys.ARCH) * '_'

# feature_name(ext) = archstr() * replace(ext[2:end], r"\." => "_")
feature_name(ext) = Symbol(archstr() * ext[2:end])
process_feature(ext) = (feature_name(ext), first(ext) == '+')

has_feature(_) = False()
@noinline function set_feature(feature::Symbol, has::Bool)
    featqn = QuoteNode(feature)
    if has
        @eval has_feature(::Val{$featqn}) = True()
    else
        @eval has_feature(::Val{$featqn}) = False()
    end
end

function host_features()
  features, features_cstring = feature_string()
  znver3 = get_cpu_name() === "znver3"
  s = Set{Symbol}()
  for ext ∈ features
    feature, has = process_feature(ext)
    if znver3 && occursin("512", ext)
      has = false
    end
    has && push!(s, feature)
  end
  Libc.free(features_cstring)
  return s
end

# Define the initial features, once, while the package loads.
function set_features!(features)
  for feature ∈ features
    push!(FEATURE_SET, feature)
    set_feature(feature, true)
  end
end

# Every later change goes through here, so that it obeys `allow_eval`.
function update_features!(features)
  for feature ∈ symdiff(FEATURE_SET, features)
    has = feature ∈ features
    if allow_eval
      @debug "Defining $(has ? "presence" : "absence") of feature $feature."
      set_feature(feature, has)
      has ? push!(FEATURE_SET, feature) : delete!(FEATURE_SET, feature)
    else
      @warn "Runtime invalidation was disabled, but the CPU info is out-of-date.\nWill continue with incorrect CPU feature flag: $feature."
    end
  end
end

reset_features!() = update_features!(host_features())

register_size(::Type{T}) where {T} = register_size()
register_size(::Type{T}) where {T<:Union{Signed,Unsigned}} = simd_integer_register_size()

function redefine_cpu_name()
    cpu = QuoteNode(Symbol(get_cpu_name()))
    if allow_eval
      @eval cpu_name() = Val{$cpu}()
    else
      @warn "Runtime invalidation was disabled, but the CPU info is out-of-date.\nWill continue with incorrect CPU name (from build time)."
    end
end

let _cpu = QuoteNode(Symbol(build_cpu_target == "native" ?
			    get_cpu_name() : build_cpu_target))
   @eval cpu_name() = Val{$_cpu}()
end
