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
    int Y = (int) (16 + 0.25679890625*z[ind+0] + 0.50412890625*z[ind+1] + 0.09790625*z[ind+2]);
    int Cb = (int) (128 - 0.168736*z[ind+0] - 0.331264*z[ind+1] +0.5*z[ind+2]);
    int Cr = (int) (128 + 0.5*z[ind+0] - 0.418688*z[ind+01] - 0.081312*z[ind+2]);

    z[ind+0] = Y;
    z[ind+1] = Cb;
    z[ind+2] = Cr;
  }


  

  // Aqui va vuestro codigo
}
  __global__ void YtoRGB1X1(int N,unsigned char *input_ptr, int *histogram_equalized) {
    int i = (blockIdx.x * blockDim.x + threadIdx.x) * 3;
    if (i + 3< N) {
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
static int eq_CPU(unsigned char *input_ptr,int * hist_seq){

    int histogram[256] = {0};

    for (int i = 0; i< height*width*3; i+=3){
        int r = input_ptr[i+0];
        int g = input_ptr[i+1];
        int b = input_ptr[i+2];
        
        int Y = (int) (16 + 0.25679890625*r + 0.50412890625*g + 0.09790625*b);
        int Cb = (int) (128 - 0.168736*r - 0.331264*g +0.5*b);
        int Cr = (int) (128 + 0.5*r - 0.418688*g - 0.081312*b);

        input_ptr[i+0] = Y;
        input_ptr[i+1] = Cb;
        input_ptr[i+2] = Cr;

        histogram[Y] += 1;
    }

    int sum = 0;

    for(int i = 0; i < 256; i++){
        sum += histogram[i];
        hist_seq[i] = (int) (((((float)sum - histogram[0]))/(((float)width*height - 1)))*255);

    }
    for (int i = 0; i< height*width*3; i+=3){
        int value_before = input_ptr[i];
        int value_after = hist_seq[value_before];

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

    cudaEvent_t E0, E1, E2, E3, E4, E5;
    float TiempoTotal, TiempoKernel;
    float TiempoHtD, TiempoDtH;
    float t1, t2, TiempoSEQ;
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

    char *input = argv[1];
    char output[] = "out_seq.jpg";
    
    if (loadImg(input, output) == 0);
    else
        return (-1);
    output_name = "output_pixel_CPU_test.jpg";

    const char* name1 = output_name.c_str();

    unsigned char *originalImage = image;


    int hist_seq[256] = {0};
    printf("Starting to process seq.. \n");
    t1=GetTime();
    for (int t = 0; t<10; t++)
      eq_CPU(image, hist_seq);
    t2=GetTime();
    TiempoSEQ = (t2 - t1) / 10.0;
    
    
    //Save the image
    printf("Saving output image..\n");
    output_name = "output_pixel_CPU.jpg";

    const char* name2 = output_name.c_str();
    stbi_write_png(name2 ,width,height,pixelWidth,image,0);


    

    printf("Image saved!\n");

    unsigned char *ima, *dZ;
    int *hist,*d_hist;
    N = height*width;
    nThreads = THREADS;
    nBlocks = (N + nThreads - 1)/nThreads;  // Funciona bien en cualquier caso
    numBytes = N * 3*sizeof(unsigned char);
    dim3 dimGrid(nBlocks, 1, 1);
    dim3 dimBlock(nThreads, 1, 1);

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
    ima = originalImage;
    stbi_write_png(name2 ,width,height,pixelWidth,ima,0);
    printf("ori: %p, Mod: %p" , originalImage, image);
    

    cudaEventRecord(E0, 0);
    cudaEventSynchronize(E0);

    //Obtenir memoria device
    cudaMalloc((float**)&dZ, numBytes); 
    cudaMalloc((float**)&d_hist, 256*sizeof(int)); 
    CheckCudaError((char *) "Obtener Memoria en el device", __LINE__); 
    //Copiar a device
    cudaMemcpy(dZ, image, numBytes, cudaMemcpyHostToDevice);
    cudaMemcpy(d_hist, hist_seq, 256*sizeof(int), cudaMemcpyHostToDevice);
    CheckCudaError((char *) "Copiar Datos Host --> Device", __LINE__);
    cudaEventRecord(E1, 0);
    cudaEventSynchronize(E1);


    //kernel
    toYCbCr<<<dimGrid, dimBlock>>>(N, dZ);
    CheckCudaError((char *) "Invocar Kernel", __LINE__);
    cudaEventRecord(E2, 0);
    cudaEventSynchronize(E2);
    cudaDeviceSynchronize(); 
    YtoRGB1X1<<<dimGrid, dimBlock>>>(N*3, dZ,d_hist);
    cudaEventRecord(E3, 0);
    cudaEventSynchronize(E3);

    // Obtener resultado
    cudaMemcpy(ima, dZ, numBytes, cudaMemcpyDeviceToHost); 
    CheckCudaError((char *) "Copiar Datos Device --> Host", __LINE__);
    
    //Alliberar memoria
    cudaDeviceSynchronize();
    cudaFree(dZ);
    cudaFree(d_hist);


    



    cudaEventRecord(E3, 0);
    cudaEventSynchronize(E3);


    cudaEventRecord(E4, 0);
    cudaEventSynchronize(E4);

    
    

    cudaEventRecord(E5, 0);
    cudaEventSynchronize(E5);

    cudaEventElapsedTime(&TiempoTotal,  E1, E4);
    cudaEventElapsedTime(&TiempoKernel, E1, E2);
    cudaEventElapsedTime(&TiempoHtD, E0, E1);
    cudaEventElapsedTime(&TiempoDtH, E3, E4);
    
    printf("Saving output image2..\n");
    //stbi_write_png(name2 ,width,height,pixelWidth,ima,0);
    if(!testToYCbCr(ima, originalImage)) {
      printf("Image is not converted to YCbCr correctly\n");
      exit(EXIT_FAILURE);
    }
    
    printf("\n\n");
    printf("nThreads: %d\n", nThreads);
    printf("nBlocks: %d\n", nBlocks);
    printf("Tiempo Global: %4.6f milseg\n", TiempoTotal);
    printf("Tiempo Kernel: %4.6f milseg\n", TiempoKernel);
    printf("Tiempo HtD: %4.6f milseg\n", TiempoHtD);
    printf("Tiempo DtH: %4.6f milseg\n", TiempoDtH);
    printf("Tiempo SEQ: %4.6f milseg\n", TiempoSEQ);

    cudaEventDestroy(E0); 
    cudaEventDestroy(E1); 
    cudaEventDestroy(E2); 
    cudaEventDestroy(E3); 
    cudaEventDestroy(E4); 
    cudaEventDestroy(E5);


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
  
  for (int i = 0; i< height*width*3; i+=3){
        int r = compare[i+0];
        int g = compare[i+1];
        int b = compare[i+2];
        
        int Y = (int) (16 + 0.25679890625*r + 0.50412890625*g + 0.09790625*b);
        int Cb = (int) (128 - 0.168736*r - 0.331264*g +0.5*b);
        int Cr = (int) (128 + 0.5*r - 0.418688*g - 0.081312*b);
        compare[i+0] = Y;
        compare[i+1] = Cb;
        compare[i+2] = Cr;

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
    stbi_write_png(name2 ,width,height,pixelWidth,ori,0);
    */

    for (int i = 0; i< height*width*3; i+=3){
        if(ima[i+0] != compare[i+0]) return false;
        if(ima[i+1] != compare[i+1]) return false;
        if(ima[i+2] != compare[i+2]) return false;
    }
    
    return true;
}
