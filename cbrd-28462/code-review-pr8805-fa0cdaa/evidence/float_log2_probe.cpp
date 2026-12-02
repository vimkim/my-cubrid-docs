#include <math.h>
#include <stdio.h>
int main(){for(unsigned n=1;n<=(1u<<24);n<<=1){unsigned a=(unsigned)(log((float)n)/log((float)2)); unsigned b=__builtin_ctz(n); if(a!=b) printf("MISMATCH n=%u float=%u exact=%u\n",n,a,b);} return 0;}
