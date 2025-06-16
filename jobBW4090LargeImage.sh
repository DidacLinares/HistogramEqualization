#!/bin/bash

### Directivas para el gestor de colas
#SBATCH --job-name=equal_hist
#SBATCH -D .
#SBATCH --output=submit-equal_hist.o%j
#SBATCH --error=submit-equal_hist.e%j
#SBATCH -A cuda
#SBATCH -p cuda

## SOLO 1 DE LAS TRES OPCIONES PUEDE ESTAR ACTIVA
## OPCION A: Usamos la RTX 4090
#SBATCH --qos=cuda4090  
#SBATCH --gres=gpu:rtx4090:1

## OPCION B: Usamos las 4 RTX 3080
##SBATCH --qos=cuda3080  
##SBATCH --gres=gpu:rtx3080:4

## OPCION C: Usamos 1 RTX 3080
##SBATCH --qos=cuda3080  
##SBATCH --gres=gpu:rtx3080:1

export PATH=/Soft/cuda/12.2.2/bin:$PATH
echo "BW imagen grande 4090"

echo "Ejecucion elemento a elemento"
./Hist-CPU-BW-E.exe IMG/IMG022.jpg
echo ""
echo "Ejecucion por filas"
./Hist-CPU-BW-F.exe IMG/IMG022.jpg
echo ""
echo "Ejecucion por filas"
./Hist-CPU-BW-C.exe IMG/IMG022.jpg
echo ""
echo "Ejecucion por bloques"
./Hist-CPU-BW-B.exe IMG/IMG022.jpg

