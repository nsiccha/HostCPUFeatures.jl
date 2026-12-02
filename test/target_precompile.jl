# Run in a fresh child with an explicit -C target and default preferences.
using Test

target = unsafe_string(Base.JLOptions().cpu_target)
cache = Base.compilecache(Base.identify_package("HostCPUFeatures"))
@test cache isa Tuple
@test all(isfile, cache)

using HostCPUFeatures
const HCF = HostCPUFeatures

@test !HCF.allow_eval
@test HCF.freeze_cpu_target == (target != "native")
@test HCF._cpu_target == target
@test Set(Symbol.(collect(HCF.FEATURE_SET))) == HCF.target_features(target)

features = (:x86_64_avx, :x86_64_avx2, :x86_64_bmi2, :x86_64_fma,
            :x86_64_avx512f, :x86_64_avx512dq, :x86_64_avx512vl)
host = HCF.host_features()
enabled = HCF.target_features(target)
for feature in features
  @test Bool(@inferred has_feature(Val(feature))) == (feature in enabled)
end
@test Bool(has_feature(Val(:unknown_feature))) == false
@test Int(register_size()) == (:x86_64_avx512f in enabled ? 64 : :x86_64_avx in enabled ? 32 : 16)

# Independent checks for the CPU baselines and explicit modifiers used by the
# parent. Intersect positive expectations with the host for portable CI runs.
if target == "znver3" || target == "generic,+avx,+avx2,+bmi2,+fma"
  for feature in features[1:4]
    @test Bool(has_feature(Val(feature))) == (feature in host)
  end
  @test !Bool(has_feature(Val(:x86_64_avx512f)))
elseif target == "generic"
  @test all(feature -> !Bool(has_feature(Val(feature))), features)
elseif target == "znver3,-avx2,-bmi2,-fma"
  @test Bool(has_feature(Val(:x86_64_avx))) == (:x86_64_avx in host)
  for feature in features[2:end]
    @test !Bool(has_feature(Val(feature)))
  end
elseif target == "native,-avx2"
  @test !Bool(has_feature(Val(:x86_64_avx2)))
end

# Initial definitions bypass no runtime policy: a later change is still denied.
@test_logs (:warn, r"Runtime invalidation was disabled") HCF.apply_features!(enabled ∪ Set([:x86_64_test_feature]))
@test !Bool(has_feature(Val(:x86_64_test_feature)))
@test "x86_64_test_feature" ∉ HCF.FEATURE_SET
@test Set(Symbol.(collect(HCF.FEATURE_SET))) == enabled

println("target=", target)
println("features=", Dict(feature => Bool(has_feature(Val(feature))) for feature in features))
println("register_size=", Int(register_size()))
println("cache=", cache)
println("package cache and target OK")
