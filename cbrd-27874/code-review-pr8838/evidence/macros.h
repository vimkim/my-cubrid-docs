#include <arpa/inet.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#define OR_BYTE_SIZE 1
#define OR_SHORT_SIZE 2
#define OR_INT_SIZE 4
#define OR_PUT_BYTE(ptr, val) \
  (*((unsigned char *) (ptr)) = (unsigned char) (val))

#define OR_GET_BYTE(ptr) \
  (*(unsigned char *) ((char *) (ptr)))

#define OR_PUT_SHORT(ptr, val) \
  (*(short *) ((char *) (ptr)) = htons ((short) (val)))

#define OR_GET_SHORT(ptr) \
  ((short) ntohs (*(short *) ((char *) (ptr))))

#define OR_PUT_INT(ptr, val) \
  (*(int *) ((char *) (ptr)) = htonl ((int) (val)))

#define OR_GET_INT(ptr) \
  ((int) ntohl (*(int *) ((char *) (ptr))))

#define OR_VAR_BIT_OOS 0x1
#define OR_VAR_BIT_LAST_ELEMENT 0x2
#define OR_VAR_FLAG_MASK 0x3

#define OR_SET_VAR_OOS(length) ((int) (length) | OR_VAR_BIT_OOS)
#define OR_SET_VAR_LAST_ELEMENT(length) ((int) (length) | OR_VAR_BIT_LAST_ELEMENT)

#define OR_GET_VAR_FLAG(length) ((int) (length) & OR_VAR_FLAG_MASK)
#define OR_GET_VAR_OFFSET(length) ((int) (length) & (~OR_VAR_FLAG_MASK))

#define OR_IS_OOS(length) (OR_GET_VAR_FLAG (length) & OR_VAR_BIT_OOS)
#define OR_IS_LAST_ELEMENT(length) (OR_GET_VAR_FLAG (length) & OR_VAR_BIT_LAST_ELEMENT)
#define OR_VAR_TABLE_ELEMENT_PTR(table, index, offset_size) \
  ((offset_size == OR_BYTE_SIZE) \
   ? (&((char *) (table))[(index)]) \
   : ((offset_size == OR_SHORT_SIZE) \
      ? ((char *) (&((short *) (table))[(index)])) \
      : ((char *) (&((int *) (table))[(index)]))))

#define OR_VAR_TABLE_ELEMENT_OFFSET_INTERNAL(table, index, offset_size) \
  ((offset_size == OR_BYTE_SIZE) \
   ? (OR_GET_VAR_OFFSET (OR_GET_BYTE (OR_VAR_TABLE_ELEMENT_PTR (table, index, offset_size)))) \
   : ((offset_size == OR_SHORT_SIZE) \
      ? (OR_GET_VAR_OFFSET (OR_GET_SHORT (OR_VAR_TABLE_ELEMENT_PTR (table, index, offset_size)))) \
      : (OR_GET_VAR_OFFSET (OR_GET_INT (OR_VAR_TABLE_ELEMENT_PTR (table, index, offset_size))))))

#define OR_VAR_TABLE_ELEMENT_LENGTH_INTERNAL(table, index, offset_size) \
  (OR_VAR_TABLE_ELEMENT_OFFSET_INTERNAL (table, (index) + 1, offset_size) \
   - OR_VAR_TABLE_ELEMENT_OFFSET_INTERNAL (table, (index), offset_size))

/* ATTRIBUTE LOCATION */
