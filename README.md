# Instrucciones de compilación y ejecución

## Compilación
make

## Ejecución

### Ejecución en boada

sbatch *.sh

**Nota:**  
El `*` hay que sustituirlo con uno de los siguientes:  
- `jobY3080LargeImage` → Algoritmo YCbCr con imagen grande en la GPU RTX 3080  
- `jobY4090LargeImage` → Algoritmo YCbCr con imagen grande en la GPU RTX 4090  
- `jobY3080SmallImage` → Algoritmo YCbCr con imagen pequeña en la GPU RTX 3080  
- `jobY4090SmallImage` → Algoritmo YCbCr con imagen pequeña en la GPU RTX 4090  
- `jobBW3080LargeImage` → Algoritmo BW con imagen grande en la GPU RTX 3080  
- `jobBW4090LargeImage` → Algoritmo BW con imagen grande en la GPU RTX 4090  
- `jobBW3080SmallImage` → Algoritmo BW con imagen pequeña en la GPU RTX 3080  
- `jobBW4090SmallImage` → Algoritmo BW con imagen pequeña en la GPU RTX 4090  

### Ecualización YCbrCr
./Hist-CPU-X.exe nombre_archivo.jpg

### Ecualización y filtro blanco y negro
./Hist-CPU-BW-X.exe fitxer.jpg

**Nota:**  
`X` indica la versión de los kernels utilizados. Debe sustituirse por una de las siguientes opciones:  
- `E` → elemento a elemento  
- `F` → por filas  
- `C` → por columnas
- `B` → a bloques