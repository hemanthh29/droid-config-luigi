/* One-time provisioning of a separate Gatekeeper identity for Luigi FPD.
 * Uses genuine Gatekeeper enroll/verify. Never deletes any identity.
 * Run only with LUIGI_FP_PROVISION set to "check" or "create".
 */
#include "identity.h"
typedef unsigned long Z;
extern void *dlopen(const char *, int);
extern void *dlsym(void *, const char *);
extern char *getenv(const char *);
extern int strcmp(const char *,const char *);
extern int access(const char *,int);
extern int open(const char *,int,...);
extern long write(int,const void *,Z);
extern int close(int), fsync(int);
extern int printf(const char *,...);
extern void exit(int);
#define FN(ret,name,args) ret (*name) args = dlsym(lib,#name); if(!name) { printf("Missing %s\n",#name); exit(1); }
struct Reader { void *p[6]; };
struct Writer { void *p[4]; };
struct Response { int code; U timeout; const unsigned char *data; U size; U padding; };
static const char path[]="/var/lib/luigi-fingerprint/newhandle";
static unsigned char password[16]={'1','1','1','1','1','1','1','1','1','1','1','1','1','1','1','1'};
__attribute__((constructor)) static void run(void) {
 const char *mode=getenv("LUIGI_FP_PROVISION");
 if(!mode) return;
 int create=!strcmp(mode,"create");
 if(!create && strcmp(mode,"check")) exit(2);
 void *lib=dlopen("libgbinder.so.1",2);
 if(!lib) { printf("libgbinder unavailable\n"); exit(1); }
 FN(void *,gbinder_servicemanager_new,(const char *))
 FN(void *,gbinder_servicemanager_get_service_sync,(void *,const char *,int *))
 FN(void *,gbinder_client_new,(void *,const char *))
 FN(void *,gbinder_client_new_request,(void *))
 FN(void,gbinder_local_request_init_writer,(void *,struct Writer *))
 FN(void,gbinder_writer_append_int32,(struct Writer *,U))
 FN(void,gbinder_writer_append_int64,(struct Writer *,unsigned long))
 FN(void,gbinder_writer_append_hidl_vec,(struct Writer *,const void *,U,U))
 FN(void *,gbinder_client_transact_sync_reply,(void *,U,void *,int *))
 FN(void,gbinder_remote_reply_init_reader,(void *,struct Reader *))
 FN(int,gbinder_reader_read_int32,(struct Reader *,int *))
 FN(const void *,gbinder_reader_read_hidl_struct1,(struct Reader *,Z))
 FN(void,gbinder_remote_reply_unref,(void *))
 FN(void,gbinder_local_request_unref,(void *))
 void *sm=gbinder_servicemanager_new("/dev/hwbinder");
 int status=-1;
 void *remote=sm?gbinder_servicemanager_get_service_sync(sm,"android.hardware.gatekeeper@1.0::IGatekeeper/default",&status):0;
 if(!remote || status) { printf("Gatekeeper service unavailable (%d)\n",status); exit(1); }
 void *client=gbinder_client_new(remote,"android.hardware.gatekeeper@1.0::IGatekeeper");
 if(!client) { printf("Cannot create Gatekeeper client\n"); exit(1); }
 if(!create) { printf("Gatekeeper connection verified\n"); exit(0); }
 U dedicated_uid=0;
 if(!luigi_uid(&dedicated_uid)) { printf("Missing or invalid dedicated UID\n"); exit(1); }
 if(!access(path,0)) { printf("Staged handle already exists; refusing enrollment\n"); exit(1); }
 unsigned char handle[256]; U len=0;
 for(int phase=0;phase<2;phase++) {
  void *req=gbinder_client_new_request(client);
  if(!req) { printf("Request allocation failed\n"); exit(1); }
  struct Writer w; gbinder_local_request_init_writer(req,&w);
  gbinder_writer_append_int32(&w,dedicated_uid);
  if(!phase) {
   gbinder_writer_append_hidl_vec(&w,password,0,1);
   gbinder_writer_append_hidl_vec(&w,password,0,1);
   gbinder_writer_append_hidl_vec(&w,password,16,1);
  } else {
   gbinder_writer_append_int64(&w,0);
   gbinder_writer_append_hidl_vec(&w,handle,len,1);
   gbinder_writer_append_hidl_vec(&w,password,16,1);
  }
  status=-1;
  void *reply=gbinder_client_transact_sync_reply(client,phase?2:1,req,&status);
  if(!reply || status) { printf("Gatekeeper phase %d transport failed (%d)\n",phase,status); exit(1); }
  struct Reader r; int transport=-1;
  gbinder_remote_reply_init_reader(reply,&r);
  if(!gbinder_reader_read_int32(&r,&transport) || transport) { printf("Invalid reply status %d\n",transport); exit(1); }
  const struct Response *resp=gbinder_reader_read_hidl_struct1(&r,24);
  if(!resp || resp->code<0 || !resp->data || !resp->size) {
   printf("Gatekeeper phase %d failed (code %d)\n",phase,resp?resp->code:-99); exit(1);
  }
  if(!phase) {
   if(resp->code || resp->size>sizeof(handle)) { printf("Unexpected handle response\n"); exit(1); }
   len=resp->size;
   for(U i=0;i<len;i++) handle[i]=resp->data[i];
  } else if(resp->size!=69) { printf("Unexpected authentication token size %u\n",resp->size); exit(1); }
  gbinder_remote_reply_unref(reply); gbinder_local_request_unref(req);
 }
 int fd=open(path,1|64|128,0600);
 if(fd<0 || write(fd,handle,len)!=(long)len || fsync(fd) || close(fd)) { printf("Cannot save staged handle\n"); exit(1); }
 for(U i=0;i<sizeof(handle);i++) ((volatile unsigned char *)handle)[i]=0;
 printf("Dedicated fingerprint handle enrolled and verified (%u bytes)\n",len);
 exit(0);
}
