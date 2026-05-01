#include <iostream>
#include <unistd.h>
#include <csignal>

int compute(int x) {
    int result = x * 42;
    return result;
}

int main() {
    std::cout << "Hello from C++ debug demo!" << std::endl;
    std::cout << "PID: " << getpid() << std::endl;
    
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
