#include <iostream>
#include <unistd.h>
#include <csignal>
#include <cstring>
#include <execinfo.h>

int compute(int x) {
    int result = x * 42;
    return result;
}

void print_stacktrace() {
    void* callstack[32];
    int frames = backtrace(callstack, 32);
    fprintf(stderr, "\n=== CRASH STACK TRACE (%d frames) ===\n", frames);
    backtrace_symbols_fd(callstack, frames, STDERR_FILENO);
    fprintf(stderr, "=====================================\n");
}

// Handles SIGSEGV: print stack trace then re-raise with default handler
void sigsegv_handler(int sig, siginfo_t* /*info*/, void* /*context*/) {
    fprintf(stderr, "\nCaught signal %d (%s)\n", sig, strsignal(sig));
    print_stacktrace();
    signal(sig, SIG_DFL);
    raise(sig);
}

// Handles SIGUSR1: trigger a deliberate null pointer dereference → SIGSEGV
void sigusr1_handler(int /*sig*/) {
    fprintf(stderr, "\nSIGUSR1 received — triggering deliberate crash...\n");
    volatile int* p = nullptr;
    *p = 42;
}

int main() {
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_sigaction = sigsegv_handler;
    sa.sa_flags = SA_SIGINFO;
    sigaction(SIGSEGV, &sa, nullptr);
    signal(SIGUSR1, sigusr1_handler);

    std::cout << "Hello from C++ debug demo!" << std::endl;
    std::cout << "PID: " << getpid() << std::endl;
    std::cout << "Send SIGUSR1 to trigger a crash and capture stack trace" << std::endl;

    int counter = 0;
    while (true) {
        int val = compute(counter);
        if (counter % 10 == 0) {
            std::cout << "Running... counter=" << counter << " val=" << val << std::endl;
        }
        sleep(5);
        counter++;
    }
    return 0;
}
