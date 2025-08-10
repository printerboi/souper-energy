To use souper, execute:

../third_party/llvm-Release-build/bin/opt -load-pass-plugin ../build/libsouperPass.so -passes='function(souper),dce' -souper-use-cegis -souper-synthesis-comps=and,or,ne,xor,const,add,sub,ashr -S souper_build.bc -o opted.bc

https://github.com/google/souper/issues/851


`env SOUPER_DEBUG=1  SOUPER_USE_CEGIS=1 time ../build/sclang++ -O3 matrix_mult.cpp  -lpthread -ldl -lm -o matrix_mult &> debug.log`

The flag souper-use-cegis has to be set

lib/Pass/pass.cpp as entry point