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



char *fileIN, *fileOUT;
unsigned char *image;
int width, height, pixelWidth; //meta info de la imagen

void CheckCudaError(char sms[], int line);
float GetTime(void);

int loadImg(char* fileIN, char* fileOUT)
{
  printf("Reading image...\n");
  image = stbi_load(fileIN, &width, &height, &pixelWidth, 0);
  if (!image) {
    fprintf(stderr, "Couldn't load image.\n");
    return (-1);
  }
  printf("Image Read. Width : %d, Height : %d, nComp: %d\n",width,height,pixelWidth);

  printf("Filtrando\n");
  //SECUENCIAL BLANCO Y NEGRO:
  for(int i=0;i<width*height*3;i=i+3){
    image[i]=image[i];
    image[i+1]=image[i+1];
    image[i+2]=image[i+2];
  }
  printf("Escribiendo\n");
  //ESCRITURA DE LA IMAGEN EN SECUENCIAL
  stbi_write_png(fileOUT,width,height,pixelWidth,image,0);
  return(0);

}

//Histogram Equalization with CPU
static int eq_CPU(unsigned char *input_ptr){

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
    int histogram_equalized[256] = {0};
    for(int i = 0; i < 256; i++){
        sum += histogram[i];
        histogram_equalized[i] = (int) (((((float)sum - histogram[0]))/(((float)width*height - 1)))*255);

    }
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

    cudaEvent_t E0, E1, E2, E3, E4, E5;
    float TiempoTotal, TiempoKernel;
    float TiempoHtD, TiempoDtH;
    float t1, t2, TiempoSEQ;

      
    float *h_x, *h_y, *H_y;
    float *d_x, *d_y;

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

    printf("Starting to process seq.. \n");
    t1=GetTime();
    for (int t = 0; t<10; t++)
      eq_CPU(image);
    t2=GetTime();
    TiempoSEQ = (t2 - t1) / 10.0;
    
    string output_name;
    //Save the image
    printf("Saving output image..\n");
    output_name = "output_pixel_CPU.jpg";

    const char* name2 = output_name.c_str();
    stbi_write_png(name2 ,width,height,pixelWidth,image,0);

    printf("Image saved!\n");

    unsigned char *ima, *dZ;

    N = height*width;
    nThreads = THREADS;
    nBlocks = (N + nThreads - 1)/nThreads;  // Funciona bien en cualquier caso
    numBytes = N * sizeof(float);
    dim3 dimGrid(nBlocks, 1, 1);
    dim3 dimBlock(nThreads, 1, 1);

    //Obtenir memoria host
    if (PINNED) {
    // Obtiene Memoria [pinned] en el host
    cudaMallocHost((unsigned char**)&ima, numBytes);
    }
    else {
      // Obtener Memoria en el host
      ima = (unsigned char*) malloc(numBytes);  
    }
    ima = image;
    cudaEventRecord(E0, 0);
    cudaEventSynchronize(E0);

    //Obtenir memoria device
    cudaMalloc((float**)&dZ, numBytes); 
    CheckCudaError((char *) "Obtener Memoria en el device", __LINE__); 
    //Copiar a device
    cudaMemcpy(dZ, image, numBytes, cudaMemcpyHostToDevice);
    CheckCudaError((char *) "Copiar Datos Host --> Device", __LINE__);
    cudaEventRecord(E1, 0);
    cudaEventSynchronize(E1);


    //kernel
    toYCbCr<<<dimGrid, dimBlock>>>(N, dZ);
    CheckCudaError((char *) "Invocar Kernel", __LINE__);
    cudaEventRecord(E2, 0);
    cudaEventSynchronize(E2);


    // Obtener resultado
    cudaMemcpy(image, dZ, numBytes, cudaMemcpyDeviceToHost); 
    CheckCudaError((char *) "Copiar Datos Device --> Host", __LINE__);
    
    //Alliberar memoria
    cudaDeviceSynchronize();
    cudaFree(dZ);


    printf("Saving output image2..\n");
    stbi_write_png(name2 ,width,height,pixelWidth,image,0);

    printf("Image saved!\n");



    cudaEventRecord(E3, 0);
    cudaEventSynchronize(E3);


    cudaEventRecord(E4, 0);
    cudaEventSynchronize(E4);

  
    

    cudaEventRecord(E5, 0);
    cudaEventSynchronize(E5);

    cudaEventElapsedTime(&TiempoTotal,  E1, E4);
    cudaEventElapsedTime(&TiempoKernel, E2, E3);
    cudaEventElapsedTime(&TiempoHtD, E1, E2);
    cudaEventElapsedTime(&TiempoDtH, E3, E4);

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
