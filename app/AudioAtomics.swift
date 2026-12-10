/// A scalar shared by the audio callback and its control or metering thread.
/// The storage has a stable address and every shared access is a relaxed, lock-free atomic operation.
final class AtomicUInt64: @unchecked Sendable {
    private let storage: UnsafeMutablePointer<UInt64>

    init(_ value: UInt64 = 0) {
        storage = .allocate(capacity: 1)
        storage.initialize(to: value)
    }

    deinit {
        storage.deinitialize(count: 1)
        storage.deallocate()
    }

    func load() -> UInt64 { separatit_atomic_load(storage) }
    func store(_ value: UInt64) { separatit_atomic_store(storage, value) }
    func loadAcquire() -> UInt64 { separatit_atomic_load_acquire(storage) }
    func storeRelease(_ value: UInt64) { separatit_atomic_store_release(storage, value) }
    func exchange(_ value: UInt64) -> UInt64 { separatit_atomic_exchange(storage, value) }
    @discardableResult func wrappingIncrement() -> UInt64 { separatit_atomic_increment(storage) }
    func formMaximum(_ value: UInt64) { separatit_atomic_max(storage, value) }
}

struct AtomicFlag: Sendable {
    private let value = AtomicUInt64()

    func load() -> Bool { value.load() != 0 }
    func store(_ enabled: Bool) { value.store(enabled ? 1 : 0) }
}
