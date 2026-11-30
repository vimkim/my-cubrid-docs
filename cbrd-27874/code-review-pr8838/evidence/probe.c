#include "macros.h"
/* old: OR_VAR_IS_NULL via OR_VAR_TABLE_ELEMENT_LENGTH_INTERNAL on a short* table; old locator flag read via OR_GET_BYTE/OR_GET_SHORT
   new: heap_recdes_read_var_offsets reads (OR_GET_BYTE/SHORT/INT) and the decision OVO(e)==OVO(n) || !OR_IS_OOS(e) */
static int old_dec(char *tbl, int os, int loc){ short *t=(short*)tbl; int isnull = (OR_VAR_TABLE_ELEMENT_LENGTH_INTERNAL(t,loc,os)) ? 0 : 1; if (isnull) return 0;
  int off = os==1? OR_GET_BYTE(OR_VAR_TABLE_ELEMENT_PTR(t,loc,os)) : os==2? OR_GET_SHORT(OR_VAR_TABLE_ELEMENT_PTR(t,loc,os)) : OR_GET_INT(OR_VAR_TABLE_ELEMENT_PTR(t,loc,os));
  return OR_IS_OOS(off)?1:0; }
static int new_dec(char *tbl,int os,int loc){ const char *e=tbl+loc*os; int a,b; if(os==1){a=OR_GET_BYTE(e);b=OR_GET_BYTE(e+1);} else if(os==2){a=OR_GET_SHORT(e);b=OR_GET_SHORT(e+2);} else {a=OR_GET_INT(e);b=OR_GET_INT(e+4);}
  return (OR_GET_VAR_OFFSET(a)==OR_GET_VAR_OFFSET(b) || !OR_IS_OOS(a)) ? 0 : 1; }
int main(void){ long n=0,bad=0; _Alignas(8) char tbl[16];
 for(int a=0;a<256;a++)for(int b=0;b<256;b++){memset(tbl,0,16);OR_PUT_BYTE(tbl+1,a);OR_PUT_BYTE(tbl+2,b); n++; if(old_dec(tbl,1,1)!=new_dec(tbl,1,1))bad++;}
 for(int a=0;a<65536;a++)for(int b=0;b<65536;b+=7){memset(tbl,0,16);OR_PUT_SHORT(tbl+2,a);OR_PUT_SHORT(tbl+4,b); n++; if(old_dec(tbl,2,1)!=new_dec(tbl,2,1))bad++;}
 srand(1); for(long i=0;i<50000000;i++){int a=(rand()&0x3fffffff)|((rand()&1)?1:0), b=rand()&0x3fffffff; if(i%3==0) b=(a&~3)|(rand()&3); memset(tbl,0,16);OR_PUT_INT(tbl+4,a);OR_PUT_INT(tbl+8,b); n++; if(old_dec(tbl,4,1)!=new_dec(tbl,4,1))bad++;}
 printf("cases=%ld mismatches=%ld\n",n,bad); return bad!=0; }
