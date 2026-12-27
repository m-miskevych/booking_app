# One in-process store shared by all threads of the single Puma process
# (DESIGN.md D8, 5.6). Scaling to more processes needs a shared store (R10).
module RateLimits
  STORE = ActiveSupport::Cache::MemoryStore.new
end
