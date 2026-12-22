# Changelog

## Unreleased

- Stop reporting features that some named x86 CPUs lack, such as SSE4.1 on
  `amdfam10` and AES on `haswell`. Recognize `znver1`.
- With `allow_runtime_invalidation`, keep the recorded feature set current after
  a change of host, and filter host features as during precompilation.

## 0.1.19

- Initialize explicit x86 CPU targets without runtime-invalidation warnings or
  method overwrites during package and image precompilation.
- Respect feature modifiers and intersect the host's features with every target
  in multi-target images, including targets containing `native`. Reuses the
  parser and CPU feature tables from [PR #28](https://github.com/JuliaSIMD/HostCPUFeatures.jl/pull/28).
