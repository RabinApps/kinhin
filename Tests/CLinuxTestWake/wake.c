// Keeps XCTest on Linux from stopping for good.
//
// XCTest waits for async work (every test's teardown included) in 0.1 s run loop slices. On Linux a slice's timer can
// be lost, and the main thread then sleeps with no timeout although the work is done
// (https://github.com/swiftlang/swift-corelibs-xctest/issues/504). Stopping the main run loop now and then makes the
// waiter look again. Starting from a constructor puts the thread in the test process only, never in its children.
#ifdef __linux__
#include <pthread.h>
#include <unistd.h>

// From CoreFoundation, which Foundation on Linux contains without exposing these headers to C.
typedef struct __CFRunLoop *CFRunLoopRef;
extern CFRunLoopRef CFRunLoopGetMain(void);
extern void CFRunLoopStop(CFRunLoopRef loop);

static void *wake(void *context) {
    for (;;) {
        usleep(250000);
        CFRunLoopStop(CFRunLoopGetMain());
    }
    return context;
}

__attribute__((constructor)) static void startWaking(void) {
    pthread_t thread;
    if (pthread_create(&thread, 0, wake, 0) == 0) pthread_detach(thread);
}
#endif
