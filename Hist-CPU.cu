#include <iostream>
#include <numeric>
#include <stdlib.h>
#include <stdio.h>
#include <sys/times.h>
#include <sys/resource.h>

using namespace std;

#define PINNED 0
#define THREADS 1024


#define STB_IMAGE_IMPLEMENTATION
#include "stb_image.h"
#define STB_IMAGE_WRITE_IMPLEMENTATION
#include "stb_image_write.h"


__global__ void toYCbCr(int N, unsigned char *z) {
  int i = blockIdx.x * blockDim.x + threadIdx.x;
  int ind = i*3;
  if (i < N) {
    int r = (int) z[ind+0];
    int g = (int) z[ind+1];
    int b = (int) z[ind+2];
    
    int Y = (int) (16000000 + 256799*r + 504129*g + 97906*b) / 1000000;
    int Cb = (int) (128000000  - 168736*r - 331264*g +500000*b) / 1000000;
    int Cr = (int) (128000000 + 500000*r - 418688*g - 81312*b) / 1000000; 

    z[ind+0] = Y;
    z[ind+1] = Cb;
    z[ind+2] = Cr;
  
  }
}

__global__ void toYCbCrFil(int Nfil, int Ncol, unsigned char *z) {
  int i = blockIdx.y * blockDim.y + threadIdx.y;
  int ind = i*3*Ncol;
  if (i < Nfil) {
      for (int j=0; j<Ncol; j++, ind += 3) {
      int r = (int) z[ind+0];
      int g = (int) z[ind+1];
      int b = (int) z[ind+2];
      
      int Y = (int) (16000000 + 256799*r + 504129*g + 97906*b) / 1000000;
      int Cb = (int) (128000000  - 168736*r - 331264*g +500000*b) / 1000000;
      int Cr = (int) (128000000 + 500000*r - 418688*g - 81312*b) / 1000000; 

      z[ind+0] = Y;
      z[ind+1] = Cb;
      z[ind+2] = Cr;
    }
  }
}
__global__ void toYCbCrCol(int Nfil, int Ncol, unsigned char *z) {
  int j = blockIdx.x * blockDim.x + threadIdx.x;
  int ind = j*3;
  if (j < Ncol) {
    for (int i=0; i<Nfil; i++, ind += 3*Ncol) {
      int r = (int) z[ind+0];
      int g = (int) z[ind+1];
      int b = (int) z[ind+2];
      
      int Y = (int) (16000000 + 256799*r + 504129*g + 97906*b) / 1000000;
      int Cb = (int) (128000000  - 168736*r - 331264*g +500000*b) / 1000000;
      int Cr = (int) (128000000 + 500000*r - 418688*g - 81312*b) / 1000000; 

      z[ind+0] = Y;
      z[ind+1] = Cb;
      z[ind+2] = Cr;
    }
  }
}
  __global__ void YtoRGB1X1(int N,unsigned char *input_ptr, int *histogram_equalized) {
      int ind = blockIdx.x * blockDim.x + threadIdx.x;
      int i = ind*3;
      if (ind< N) {
          int value_before = input_ptr[i];
          int value_after = histogram_equalized[value_before];
  
         input_ptr[i] = value_after;

          int y = input_ptr[i+0];
          int cb = input_ptr[i+1];
          int cr = input_ptr[i+2];

          int R = max(0, min(255, (int) (y + 1.402*(cr-128))));
          int G = max(0, min(255, (int) (y - 0.344136*(cb-128) - 0.714136*(cr-128))));
          int B = max(0, min(255, (int) (y + 1.772*(cb- 128))));

          input_ptr[i+0] = R;
          input_ptr[i+1] = G;
          input_ptr[i+2] = B;
    }
  }

  __global__ void YtoRGBfil(int Nfil, int Ncol, unsigned char *input_ptr, int *histogram_equalized) {
  int i = blockIdx.y * blockDim.y + threadIdx.y;
  int ind = i * Ncol * 3;

  if (i < Nfil) {
    for (int j=0; j<Ncol; j++, ind+=3) {
          int value_before = input_ptr[ind];
          int value_after = histogram_equalized[value_before];
  
         input_ptr[ind] = value_after;
  
          int y = input_ptr[ind+0];
          int cb = input_ptr[ind+1];
          int cr = input_ptr[ind+2];
  
          int R = max(0, min(255, (int) (y + 1.402*(cr-128))));
          int G = max(0, min(255, (int) (y - 0.344136*(cb-128) - 0.714136*(cr-128))));
          int B = max(0, min(255, (int) (y + 1.772*(cb- 128))));
  
          input_ptr[ind+0] = R;
          input_ptr[ind+1] = G;
          input_ptr[ind+2] = B;  
    
    }
  }
}

__global__ void YtoRGBcol(int Nfil, int Ncol, unsigned char *input_ptr, int *histogram_equalized) { 
    int j = blockIdx.x * blockDim.x + threadIdx.x;

    if (j < Ncol) {
        int ind = j * 3;

        for (int i = 0; i < Nfil; i++, ind += Ncol * 3) {
            int value_before = input_ptr[ind];
            int value_after = histogram_equalized[value_before];

            input_ptr[ind] = value_after;

            int y  = input_ptr[ind + 0];
            int cb = input_ptr[ind + 1];
            int cr = input_ptr[ind + 2];

            int R = max(0, min(255, (int)(y + 1.402 * (cr - 128))));
            int G = max(0, min(255, (int)(y - 0.344136 * (cb - 128) - 0.714136 * (cr - 128))));
            int B = max(0, min(255, (int)(y + 1.772 * (cb - 128))));

            input_ptr[ind + 0] = R;
            input_ptr[ind + 1] = G;
            input_ptr[ind + 2] = B;
        }
    }
}

__global__ void YtoRGBBlock_shared(int Nfil, int Ncol, unsigned char *input_ptr, int *histogram_equalized) {
    int i = blockIdx.y * blockDim.y + threadIdx.y;
    int j = blockIdx.x * blockDim.x + threadIdx.x;

    int tx = threadIdx.x;
    int ty = threadIdx.y;

    __shared__ unsigned char tile_Y[16][16];
    __shared__ unsigned char tile_Cb[16][16];
    __shared__ unsigned char tile_Cr[16][16];

    if (i < Nfil && j < Ncol) {
        int ind = (i * Ncol + j) * 3;

        tile_Y[ty][tx]  = input_ptr[ind + 0];
        tile_Cb[ty][tx] = input_ptr[ind + 1];
        tile_Cr[ty][tx] = input_ptr[ind + 2];

        __syncthreads();

        unsigned char Y_eq = histogram_equalized[tile_Y[ty][tx]];
        int Cb = tile_Cb[ty][tx];
        int Cr = tile_Cr[ty][tx];

        int R = max(0, min(255, (int)(Y_eq + 1.402 * (Cr - 128))));
        int G = max(0, min(255, (int)(Y_eq - 0.344136 * (Cb - 128) - 0.714136 * (Cr - 128))));
        int B = max(0, min(255, (int)(Y_eq + 1.772 * (Cb - 128))));

        input_ptr[ind + 0] = R;
        input_ptr[ind + 1] = G;
        input_ptr[ind + 2] = B;
    }
}

__global__ void YtoRGBBlock_noShared(int Nfil, int Ncol, unsigned char *input_ptr, int *histogram_equalized) {
    int i = blockIdx.y * blockDim.y + threadIdx.y; 
    int j = blockIdx.x * blockDim.x + threadIdx.x;

    if (i < Nfil && j < Ncol) {
        int ind = (i * Ncol + j) * 3;

        unsigned char Y  = input_ptr[ind + 0];
        unsigned char Cb = input_ptr[ind + 1];
        unsigned char Cr = input_ptr[ind + 2];

        unsigned char Y_eq = histogram_equalized[Y];

        int R = max(0, min(255, (int)(Y_eq + 1.402 * (Cr - 128))));
        int G = max(0, min(255, (int)(Y_eq - 0.344136 * (Cb - 128) - 0.714136 * (Cr - 128))));
        int B = max(0, min(255, (int)(Y_eq + 1.772 * (Cb - 128))));

        input_ptr[ind + 0] = R;
        input_ptr[ind + 1] = G;
        input_ptr[ind + 2] = B;
    }
}



__global__ void histo_kernel(int N, unsigned char *input_ptr,  int *histogram_equalized ) {
  __shared__ unsigned int temp[256];
  temp[threadIdx.x] = 0;
  __syncthreads();

  int i = threadIdx.x + blockIdx.x * blockDim.x;
  int ind = i*3;
  int offset = blockDim.x * gridDim.x;

  while (i < N) {
    atomicAdd( &temp[input_ptr[ind]], 1);
    i += offset;
  } 
  __syncthreads();

  atomicAdd( &(histogram_equalized[threadIdx.x]), temp[threadIdx.x] );
}



char *fileIN, *fileOUT;
unsigned char *image;
int width, height, pixelWidth; //meta info de la imagen

void CheckCudaError(char sms[], int line);
float GetTime(void);
bool testToYCbCr(unsigned char *ima, unsigned char *ori);

int loadImg(char* fileIN, char* fileOUT)
{
  printf("Reading image...\n");
  image = stbi_load(fileIN, &width, &height, &pixelWidth, 0);
  if (!image) {
    fprintf(stderr, "Couldn't load image.\n");
    return (-1);
  }
  printf("Image Read. Width : %d, Height : %d, nComp: %d\n",width,height,pixelWidth);
  return(0);

}

//Histogram Equalization with CPU
static int eq_CPU_RBGtoY(unsigned char *input_ptr){

    for (int i = 0; i< height*width*3; i+=3){
        int r = input_ptr[i+0];
        int g = input_ptr[i+1];
        int b = input_ptr[i+2];
        int Y = (int) (16000000 + 256799*r + 504129*g + 97906*b) / 1000000;
        int Cb = (int) (128000000  - 168736*r - 331264*g +500000*b) / 1000000;
        int Cr = (int) (128000000 + 500000*r - 418688*g - 81312*b) / 1000000; 

        input_ptr[i+0] = Y;
        input_ptr[i+1] = Cb;
        input_ptr[i+2] = Cr;
    }
    return 0;
}

static int eq_CPU_Histo(unsigned char *input_ptr,int* histogram){

    for (int i = 0; i< height*width*3; i+=3){
        histogram[input_ptr[i+0]] += 1;
    }
    return 0;
}

static int eq_CPU_Histo_Equalization(unsigned char *input_ptr,int* histogram,int* histogram_equalized){

    int sum = 0;
    for(int i = 0; i < 256; i++){
        sum += histogram[i];
        histogram_equalized[i] = (int) (((((float)sum - histogram[0]))/(((float)width*height - 1)))*255);
    }

    return 0;
}

static int eq_CPU_YtoRGB(unsigned char *input_ptr,int * histogram_equalized){

    for (int i = 0; i< height*width*3; i+=3){
        int value_before = input_ptr[i];
        int value_after = histogram_equalized[value_before];

        input_ptr[i] = value_after;

        int y = input_ptr[i+0];
        int cb = input_ptr[i+1];
        int cr = input_ptr[i+2];

        int R = max(0, min(255, (int) (y + 1.402*(cr-128))));
        int G = max(0, min(255, (int) (y - 0.344136*(cb-128) - 0.714136*(cr-128))));
        int B = max(0, min(255, (int) (y + 1.772*(cb- 128))));

        input_ptr[i+0] = R;
        input_ptr[i+1] = G;
        input_ptr[i+2] = B;
    }

    return 0;
}

int main(int argc, char** argv)
{
    unsigned int N;
    unsigned int numBytes;
    unsigned int nBlocks, nThreads;

    cudaEvent_t E0, E1, E2, E3, E4, E5, E6, E7, E8, E9, E10, E11;
    float TiempoTotal, TiempoKernel;
    float TiempoHtD, TiempoDtH;
    float t1, t2, t3, t4, t5, TiempoSEQ, TiempoSEQ_RGBtoY, TiempoSEQ_YtoRGB,
    TiempoSEQ_Histo, TiempoSEQ_HistoEqualization;
    string output_name;

      

    if (argc!=2) {
      printf("Command line: %s image_path \n", argv[0]);
      exit(EXIT_FAILURE);
    }

    cudaEventCreate(&E0);
    cudaEventCreate(&E1);
    cudaEventCreate(&E2);
    cudaEventCreate(&E3);
    cudaEventCreate(&E4);
    cudaEventCreate(&E5);
    cudaEventCreate(&E6);
    cudaEventCreate(&E7);
    cudaEventCreate(&E8);
    cudaEventCreate(&E9);
    cudaEventCreate(&E10);
    cudaEventCreate(&E11);
    char *input = argv[1];
    char output[] = "out_seq.jpg";
    
    if (loadImg(input, output) == 0);
    else
        return (-1);
    output_name = "output_pixel_CPU_test.jpg";

    const char* name1 = output_name.c_str();
    N = height*width;
    numBytes = N * 3*sizeof(unsigned char);
    unsigned char *originalImage = (unsigned char*)malloc(numBytes);
    memcpy(originalImage,image,numBytes);

    printf("Starting to process seq.. \n");
    t1=GetTime();
    eq_CPU_RBGtoY(image);
    t2=GetTime();
    int histogram[256] = {0};
    eq_CPU_Histo(image,histogram);
    t3=GetTime();
    int histogram_equalized[256] = {0};
    eq_CPU_Histo_Equalization(image,histogram,histogram_equalized);
    t4=GetTime();
    eq_CPU_YtoRGB(image,histogram_equalized);
    t5=GetTime();

    TiempoSEQ = (t5 - t1);
    TiempoSEQ_RGBtoY = (t2-t1);
    TiempoSEQ_Histo = (t3-t2);
    TiempoSEQ_HistoEqualization = (t4-t3);
    TiempoSEQ_YtoRGB = (t5-t4);
    
    //Save the image
    printf("Saving output image..\n");
    output_name = "output_pixel_CPU.jpg";

    const char* name2 = output_name.c_str();
    stbi_write_png(name2 ,width,height,pixelWidth,image,0);

    printf("Image saved!\n");

    unsigned char *ima, *dZ;
    int *hist,*d_hist;
    nThreads = THREADS;
    nBlocks = (N + nThreads - 1)/nThreads;  // Funciona bien en cualquier caso
    

    //Obtenir memoria host
    if (PINNED) {
    // Obtiene Memoria [pinned] en el host
    cudaMallocHost((unsigned char**)&ima, numBytes);
    cudaMallocHost((int**)&hist, 256*sizeof(int));
    }
    else {
      // Obtener Memoria en el host
      ima = (unsigned char*) malloc(numBytes);  
      hist = (int*) malloc(256*sizeof(int));
    }    

    cudaEventRecord(E0, 0);
    cudaEventSynchronize(E0);

    //Obtenir memoria device
    cudaMalloc((float**)&dZ, numBytes); 

    cudaMalloc((float**)&d_hist, 256*sizeof(int)); 

    CheckCudaError((char *) "Obtener Memoria en el device", __LINE__); 
    //Copiar a device
    cudaMemcpy(dZ, originalImage, numBytes, cudaMemcpyHostToDevice);
    
    for(int i = 0; i < 256; ++i) hist[i] = 0;
    cudaMemcpy(d_hist, hist, 256*sizeof(int), cudaMemcpyHostToDevice);

    CheckCudaError((char *) "Copiar Datos Host --> Device", __LINE__);
    cudaEventRecord(E1, 0);
    cudaEventSynchronize(E1);
    
    dim3 dimGrid(nBlocks, 1, 1);
    dim3 dimBlock(nThreads, 1, 1);
    /*
    //kernel
    toYCbCr<<<dimGrid, dimBlock>>>(N, dZ);
    cudaDeviceSynchronize();
    CheckCudaError((char *) "Invocar Kernel", __LINE__);
    cudaEventRecord(E2, 0);
    cudaEventSynchronize(E2);

    
    int nThreadsCol = 16 * 16;
    int nBlocksCol = (width + nThreadsCol - 1)/nThreadsCol;  // Funciona bien en cualquier caso
    dim3 dimGridCol(nBlocksCol, 1, 1);
    dim3 dimBlockCol(nThreadsCol, 1, 1);
    //kernel
    toYCbCrFil<<<dimGridCol, dimBlockCol>>>(height, width, dZ);
    cudaDeviceSynchronize();
    CheckCudaError((char *) "Invocar Kernel", __LINE__);
    cudaEventRecord(E2, 0);
    cudaEventSynchronize(E2);
    */
    int nThreadsFil = 16 * 16;
    int nBlocksFil = (height + nThreadsFil - 1)/nThreadsFil;  // Funciona bien en cualquier caso
    dim3 dimGridFil(1, nBlocksFil, 1);
    dim3 dimBlockFil(1, nThreadsFil, 1);
    //kernel
    toYCbCrFil<<<dimGridFil, dimBlockFil>>>(height, width, dZ);
    cudaDeviceSynchronize();
    CheckCudaError((char *) "Invocar Kernel", __LINE__);
    cudaEventRecord(E2, 0);
    cudaEventSynchronize(E2);
    
    

    int nThreads2 = 256;
    int nBlocks2 = (N + nThreads2 - 1)/nThreads2;  // Funciona bien en cualquier caso
    dim3 dimGrid2(nBlocks2, 1, 1);
    dim3 dimBlock2(nThreads2, 1, 1);

    histo_kernel<<<dimGrid2, dimBlock2>>>(N, dZ, d_hist);

    cudaDeviceSynchronize();
    CheckCudaError((char *) "invocar Histo Kernel", __LINE__);
    cudaEventRecord(E3, 0);
    cudaEventSynchronize(E3);
    cudaMemcpy(hist, d_hist, 256*sizeof(int), cudaMemcpyDeviceToHost); 
    cudaDeviceSynchronize(); 

    CheckCudaError((char *) "Copiar Datos Device --> Host", __LINE__);
    cudaEventRecord(E4, 0);
    cudaEventSynchronize(E4);
    int sum = 0;

    for(int i = 0; i < 256; i++){
        sum += hist[i];
        hist[i] = (int) (((((float)sum - hist[0]))/(((float)width*height - 1)))*255);

    }
    cudaEventRecord(E5, 0);
    cudaEventSynchronize(E5);
    cudaMemcpy(d_hist, hist, 256*sizeof(int), cudaMemcpyHostToDevice);

    cudaDeviceSynchronize(); 
    CheckCudaError((char *) "Copiar Datos Host ---> Device", __LINE__);
    cudaEventRecord(E6, 0);
    cudaEventSynchronize(E6);
    YtoRGB1X1<<<dimGrid, dimBlock>>>(N, dZ,d_hist);
    //dim3 blockSizeB(16, 16);
    //dim3 gridSizeB((width + 15) / 16, (height + 15) / 16);
    //YtoRGB_shared<<<gridSizeB, blockSizeB>>>(height, width, dZ, d_hist);
    CheckCudaError((char *) "invocar Kernel YtoRGB", __LINE__);
    /*int nThreadsf = 16 * 16;
    int nBlocksf = (height + nThreadsf - 1)/nThreadsf;  // Funciona bien en cualquier caso

    dim3 dimGridF(1, nBlocksf, 1);
    dim3 dimBlockF(1, nThreadsf, 1);
    YtoRGBfil<<<dimGridF, dimBlockF>>>(height,width, dZ,d_hist);*/
    
    /*int nThreadsc = 16 * 16;
    // nBlocks = Ncol/nThreads;  // Solo funciona bien si Ncol multiplo de nThreads
    int nBlocksc = (width + nThreadsc - 1)/nThreadsc;  // Funciona bien en cualquier caso

    dim3 dimGridC(nBlocksc, 1, 1);
    dim3 dimBlockC(nThreadsc, 1, 1);
    YtoRGBcol<<<dimGridC, dimBlockC>>>(height,width, dZ,d_hist);*/


    // Obtener resultado
    cudaEventRecord(E7, 0);
    cudaEventSynchronize(E7);
    cudaMemcpy(ima, dZ, numBytes, cudaMemcpyDeviceToHost); 
    CheckCudaError((char *) "Copiar Datos Device --> Host", __LINE__);
    
    //Alliberar memoria
    cudaDeviceSynchronize();
    cudaEventRecord(E8, 0);
    cudaEventSynchronize(E8);
    cudaFree(dZ);
    cudaFree(d_hist);
 
    float TiempoKernelRBGtoY, TiempoKernelYtoRGB, TiempoHistoKernel, 
    TiempoHistoToCPU, TiempoCalculoCPU,TiempoHistoToGPU;
    cudaEventElapsedTime(&TiempoTotal,  E0, E8);
    cudaEventElapsedTime(&TiempoKernelRBGtoY, E1, E2);
    cudaEventElapsedTime(&TiempoHistoKernel, E2, E3);
    cudaEventElapsedTime(&TiempoHistoToCPU, E3, E4);
    cudaEventElapsedTime(&TiempoCalculoCPU, E4, E5);
    cudaEventElapsedTime(&TiempoHistoToGPU, E5, E6);
    cudaEventElapsedTime(&TiempoKernelYtoRGB, E6, E7);
    cudaEventElapsedTime(&TiempoHtD, E0, E1);
    cudaEventElapsedTime(&TiempoDtH, E7, E8);
    
    printf("Saving output image2..\n");
    stbi_write_png("imatge_kernel.jpg" ,width,height,pixelWidth,ima,0);
    if(!testToYCbCr(ima, originalImage)) {
      printf("Image is not converted to YCbCr correctly\n");
    stbi_write_png("imatge_original.jpg" ,width,height,pixelWidth,originalImage,0);

      exit(EXIT_FAILURE);
    }

    
    printf("\n\n");
    printf("nThreads: %d\n", nThreads);
    printf("nBlocks: %d\n", nBlocks);
    printf("Tiempo Global: %4.6f milseg\n", TiempoTotal);
    printf("Tiempo Kernel RGBtoY: %4.6f milseg\n", TiempoKernelRBGtoY);
    printf("Tiempo Kernel Histo: %4.6f milseg\n", TiempoHistoKernel);
    printf("Tiempo Histo to CPU: %4.6f milseg\n", TiempoHistoToCPU);
    printf("Tiempo calculo CPU Histo: %4.6f milseg\n", TiempoCalculoCPU);
    printf("Tiempo Histo to GPU: %4.6f milseg\n", TiempoHistoToGPU);
    printf("Tiempo Kernel YtoRGB: %4.6f milseg\n", TiempoKernelYtoRGB);
    printf("Tiempo HtD: %4.6f milseg\n", TiempoHtD);
    printf("Tiempo DtH: %4.6f milseg\n", TiempoDtH);
    printf("Tiempo SEQ RGBtoY: %4.6f milseg\n", TiempoSEQ_RGBtoY);
    printf("Tiempo SEQ Histo: %4.6f milseg\n", TiempoSEQ_Histo);
    printf("Tiempo SEQ HistoEqualization: %4.6f milseg\n", TiempoSEQ_HistoEqualization);
    printf("Tiempo SEQ YtoRGB: %4.6f milseg\n", TiempoSEQ_YtoRGB);
    printf("Tiempo SEQ total: %4.6f milseg\n", TiempoSEQ);

    cudaEventDestroy(E0); 
    cudaEventDestroy(E1); 
    cudaEventDestroy(E2); 
    cudaEventDestroy(E3); 
    cudaEventDestroy(E4); 
    cudaEventDestroy(E5);
    cudaEventDestroy(E6); 
    cudaEventDestroy(E7); 
    cudaEventDestroy(E8); 
    cudaEventDestroy(E9); 
    cudaEventDestroy(E10); 
    cudaEventDestroy(E11);

    // Test resultat 

    return 0;
}

void CheckCudaError(char sms[], int line) {
  cudaError_t error;
 
  error = cudaGetLastError();
  if (error) {
    printf("(ERROR) %s - %s in %s at line %d\n", sms, cudaGetErrorString(error), __FILE__, line);
    exit(EXIT_FAILURE);
  }
}

float GetTime(void)        {
  struct timeval tim;
  struct rusage ru;
  getrusage(RUSAGE_SELF, &ru);
  tim=ru.ru_utime;
  return ((double)tim.tv_sec + (double)tim.tv_usec / 1000000.0)*1000.0;
}

bool testToYCbCr(unsigned char *ima, unsigned char *ori) {
  unsigned char *compare = ori;
  int histogram[256] = {0};
  for (int i = 0; i< height*width*3; i+=3){
        int r = compare[i+0];
        int g = compare[i+1];
        int b = compare[i+2];

        int Y = (int) (16000000 + 256799*r + 504129*g + 97906*b) / 1000000;
        int Cb = (int) (128000000  - 168736*r - 331264*g +500000*b) / 1000000;
        int Cr = (int) (128000000 + 500000*r - 418688*g - 81312*b) / 1000000; 

        compare[i+0] = Y;
        compare[i+1] = Cb;
        compare[i+2] = Cr;

        histogram[Y] += 1;
    }
    //Save the image
    /*
    string output_name;
    output_name = "output_pixel_tested.jpg";
    const char* name1 = output_name.c_str();
    stbi_write_png(name1 ,width,height,pixelWidth,ima,0);
    //Save the image

    output_name = "output_pixel_originalTest.jpg";
    const char* name2 = output_name.c_str();
    stbi_write_png(name2 ,width,height,pixelWidth,ori,0);*/
    int sum = 0;
    int histogram_equalized[256] = {0};
    for(int i = 0; i < 256; i++){
        sum += histogram[i];
        histogram_equalized[i] = (int) (((((float)sum - histogram[0]))/(((float)width*height - 1)))*255);

    }
    for (int i = 0; i< height*width*3; i+=3){
        int value_before = compare[i];
        int value_after = histogram_equalized[value_before];

        compare[i] = value_after;
        int y = compare[i+0];
        int cb = compare[i+1];
        int cr = compare[i+2];
          
        int R = max(0, min(255, (int) (y + 1.402*(cr-128))));
        int G = max(0, min(255, (int) (y - 0.344136*(cb-128) - 0.714136*(cr-128))));
        int B = max(0, min(255, (int) (y + 1.772*(cb- 128))));

        compare[i+0] = R;
        compare[i+1] = G;
        compare[i+2] = B;
    }

for (int i = 0; i < height * width * 3; i += 3) {
    if (abs((int)ima[i+0] - (int)compare[i+0]) > 0 ||
        abs((int)ima[i+1] - (int)compare[i+1]) > 0 ||
        abs((int)ima[i+2] - (int)compare[i+2]) > 0) {

        printf("Mismatch at pixel %d: \n", i);
        printf("Y  GPU: %d, CPU: %d\n", ima[i+0], compare[i+0]);
        printf("Cb GPU: %d, CPU: %d\n", ima[i+1], compare[i+1]);
        printf("Cr GPU: %d, CPU: %d\n", ima[i+2], compare[i+2]);
    }
   if (ima[i+0] != compare[i+0] ||
       ima[i+1] != compare[i+1] ||
       ima[i+2] != compare[i+2]) {
        return false;
        }
}
    
    return true;
}
