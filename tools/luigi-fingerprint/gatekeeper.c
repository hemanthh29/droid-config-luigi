/* Luigi FPD uses Gatekeeper uid 0. Keep its hardware-backed identity separate
 * from Android uid 0. Only translate FPD's verify request; never synthesize
 * responses or permit Gatekeeper deletion/enrollment through this adapter.
 */
#include "identity.h"
extern void syslog(int,const char *,...);
extern void *dlsym(void *,const char *);
extern long readlink(const char *,char *,unsigned long);
extern int strcmp(const char *,const char *), strncmp(const char *,const char *,unsigned long);
static int active;
static U dedicated_uid;
static int have_uid;
__attribute__((constructor)) static void init(void) {
 have_uid=luigi_uid(&dedicated_uid);
 char exe[256]; long n=readlink("/proc/self/exe",exe,sizeof(exe)-1);
 if(n>0 && n<(long)sizeof(exe)) {
  exe[n]=0; active=!strcmp(exe,"/usr/libexec/sailfish-fpd/fpslave");
 } else active=1;
}
static int is_gk(void *client) {
 const char *(*f)(void *)=dlsym((void *)-1,"gbinder_client_interface");
 const char *s=f?f(client):0;
 return s && !strncmp(s,"android.hardware.gatekeeper@",28);
}
struct Record { void *req,*writer; int translated; };
static __thread struct Record records[64];
static __thread unsigned next;
void *gbinder_client_new_request(void *client) {
 void *(*f)(void *)=dlsym((void *)-1,"gbinder_client_new_request");
 void *req=f?f(client):0;
 if(active && req && is_gk(client)) {
  struct Record *r=&records[next++%64];
  r->req=req; r->writer=0; r->translated=0;
 }
 return req;
}
void gbinder_local_request_init_writer(void *req,void *writer) {
 void (*f)(void *,void *)=dlsym((void *)-1,"gbinder_local_request_init_writer");
 if(f) f(req,writer);
 if(active) for(unsigned i=0;i<64;i++) if(records[i].req==req) records[i].writer=writer;
}
void gbinder_writer_append_int32(void *writer,U value) {
 if(active) for(unsigned i=0;i<64;i++) if(records[i].writer==writer) {
  if(!records[i].translated && value==0 && have_uid) {
   value=dedicated_uid; records[i].translated=1;
  }
  records[i].writer=0; break;
 }
 void (*f)(void *,U)=dlsym((void *)-1,"gbinder_writer_append_int32");
 if(f) f(writer,value);
}
void *gbinder_client_transact_sync_reply(void *client,U code,void *req,int *status) {
 if(active && is_gk(client)) {
  int ok=0;
  for(unsigned i=0;i<64;i++) if(records[i].req==req) {
   ok=records[i].translated; records[i].req=0; records[i].writer=0; break;
  }
  if(code!=2 || !ok) { if(status) *status=-1; return 0; }
 }
 void *(*f)(void *,U,void *,int *)=dlsym((void *)-1,"gbinder_client_transact_sync_reply");
 if(!f) { if(status) *status=-1; return 0; }
 void *reply=f(client,code,req,status);
 if(active && is_gk(client)) {
  static __thread int reported;
  if(!reported++) syslog(6,"Luigi fingerprint Gatekeeper verify routed to dedicated identity");
 }
 return reply;
}
