FROM ubuntu:22.04 AS builder
RUN apt-get update && apt-get install -y g++ && rm -rf /var/lib/apt/lists/*
COPY hello.cpp /app/hello.cpp
WORKDIR /app
# Compile with debug symbols and -rdynamic so backtrace_symbols() resolves names
RUN g++ -g -O0 -rdynamic -o hello hello.cpp

FROM ubuntu:22.04
RUN apt-get update && apt-get install -y libstdc++6 && rm -rf /var/lib/apt/lists/*
COPY --from=builder /app/hello /app/hello
WORKDIR /app
CMD ["./hello"]
