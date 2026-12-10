#ifndef SEPARATIT_AUDIO_ATOMICS_H
#define SEPARATIT_AUDIO_ATOMICS_H

#include <stdint.h>

_Static_assert(__atomic_always_lock_free(sizeof(uint64_t), 0), "Audio atomics must be lock-free");

static inline uint64_t separatit_atomic_load(const uint64_t *storage) {
    return __atomic_load_n(storage, __ATOMIC_RELAXED);
}

static inline void separatit_atomic_store(uint64_t *storage, uint64_t value) {
    __atomic_store_n(storage, value, __ATOMIC_RELAXED);
}

// A queue cursor is published after the samples it covers, and read before them.
static inline uint64_t separatit_atomic_load_acquire(const uint64_t *storage) {
    return __atomic_load_n(storage, __ATOMIC_ACQUIRE);
}

static inline void separatit_atomic_store_release(uint64_t *storage, uint64_t value) {
    __atomic_store_n(storage, value, __ATOMIC_RELEASE);
}

static inline uint64_t separatit_atomic_exchange(uint64_t *storage, uint64_t value) {
    return __atomic_exchange_n(storage, value, __ATOMIC_RELAXED);
}

static inline uint64_t separatit_atomic_increment(uint64_t *storage) {
    return __atomic_add_fetch(storage, 1, __ATOMIC_RELAXED);
}

static inline void separatit_atomic_max(uint64_t *storage, uint64_t value) {
    __atomic_fetch_max(storage, value, __ATOMIC_RELAXED);
}

#endif
