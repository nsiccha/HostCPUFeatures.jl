# Run in a fresh child with -C native and allow_runtime_invalidation = true.
using HostCPUFeatures, Test
const HCF = HostCPUFeatures

function check(features)
  @test HCF.FEATURE_SET == features
  for feature in union(HCF.host_features(), HCF.X86_CPU_FEATURES["skylake-avx512"])
    @test Bool(Base.invokelatest(has_feature, Val(feature))) == (feature in features)
  end
end

@test HCF.allow_eval
@test !HCF.freeze_cpu_target
check(HCF.host_features())

HCF.make_generic("generic")
check(HCF.target_features("generic"))
@test Int(register_size()) == 16

HCF.reset_features!()
check(HCF.host_features())
println("runtime target OK")
