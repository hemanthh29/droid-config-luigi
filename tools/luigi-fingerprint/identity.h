/* The dedicated UID is generated per installation and kept in a root-only
 * directory. Never fall back to Android user 0 if it cannot be read. */
typedef unsigned int U;
extern int open(const char *,int,...), close(int);
extern long read(int,void *,unsigned long);
static int luigi_uid(U *out) {
 char b[24]; int fd=open("/var/lib/luigi-fingerprint/uid",0|0x20000);
 if(fd<0) return 0;
 long n=read(fd,b,sizeof(b)); close(fd);
 if(n<1 || n>11) return 0;
 unsigned long v=0; long i=0;
 for(;i<n && b[i]>='0' && b[i]<='9';i++) v=v*10+(b[i]-'0');
 if(!i || (i<n && !(i==n-1 && b[i]=='\n')) || v<0x60000000ul || v>0x7ffffffeul) return 0;
 *out=(U)v; return 1;
}
