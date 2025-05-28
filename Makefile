CUDA_HOME   = /Soft/cuda/12.2.2

NVCC        = $(CUDA_HOME)/bin/nvcc
ARCH       = -gencode arch=compute_86,code=sm_86 -gencode arch=compute_89,code=sm_89
NVCC_FLAGS  = -O3 -Wno-deprecated-gpu-targets -I$(CUDA_HOME)/include $(ARCH) --ptxas-options=-v -I$(CUDA_HOME)/sdk/CUDALibraries/common/inc
LD_FLAGS    = -Wno-deprecated-gpu-targets -lcudart -Xlinker -rpath,$(CUDA_HOME)/lib64 -I$(CUDA_HOME)/sdk/CUDALibraries/common/lib
##LD_FLAGS    = -Wno-deprecated-gpu-targets -lcudart -Xlinker -rpath,$(CUDA_HOME)/lib64 -I$(CUDA_HOME)/sdk/CUDALibraries/common/lib

EXEF        = Hist-CPU-F.exe
OBJF        = Hist-CPU-F.o

EXEC        = Hist-CPU-C.exe
OBJC        = Hist-CPU-C.o

EXEE        = Hist-CPU-E.exe
OBJE        = Hist-CPU-E.o

EXEB        = Hist-CPU-B.exe
OBJB        = Hist-CPU-B.o

default: $(EXEF) $(EXEC) $(EXEE) $(EXEB)

files: $(EXEF)

columnes: $(EXEC)

elements: $(EXEE)

blocks: $(EXEB)

Hist-CPU-F.o: Hist-CPU-F.cu
	$(NVCC) -c -o $@ Hist-CPU-F.cu $(NVCC_FLAGS) -I/Soft/stb/20200430

Hist-CPU-C.o: Hist-CPU-C.cu
	$(NVCC) -c -o $@ Hist-CPU-C.cu $(NVCC_FLAGS) -I/Soft/stb/20200430

Hist-CPU-E.o: Hist-CPU-E.cu
	$(NVCC) -c -o $@ Hist-CPU-E.cu $(NVCC_FLAGS) -I/Soft/stb/20200430

Hist-CPU-B.o: Hist-CPU-B.cu
	$(NVCC) -c -o $@ Hist-CPU-B.cu $(NVCC_FLAGS) -I/Soft/stb/20200430

$(EXEF): $(OBJF)
	$(NVCC) $(OBJF) -o $(EXEF) $(LD_FLAGS)

$(EXEC): $(OBJC)
	$(NVCC) $(OBJC) -o $(EXEC) $(LD_FLAGS)

$(EXEE): $(OBJE)
	$(NVCC) $(OBJE) -o $(EXEE) $(LD_FLAGS)

$(EXEB): $(OBJB)
	$(NVCC) $(OBJB) -o $(EXEB) $(LD_FLAGS)

clean:
	rm -rf *.o *.exe *.jpg
