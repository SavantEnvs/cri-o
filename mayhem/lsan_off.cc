// Leak detection is disabled at build time for every ASan target (fleet policy);
// ASan itself stays fully active.
extern "C" int __lsan_is_turned_off() { return 1; }
