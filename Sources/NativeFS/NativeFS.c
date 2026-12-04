#include "NativeFS.h"
#include <fcntl.h>
FTS *ds_walk(const char *path) {
    char *roots[] = {(char *)path, NULL};
    return fts_open(roots, FTS_NOCHDIR | FTS_PHYSICAL | FTS_XDEV, NULL);
}
int ds_bind(sqlite3_stmt *s,int i,const char *value) {
    return sqlite3_bind_text(s,i,value,-1,SQLITE_TRANSIENT);
}
int ds_hash_open(const char *path) {
    return open(path,O_RDONLY | O_NONBLOCK | O_NOFOLLOW_ANY | O_CLOEXEC);
}
#include <sys/resource.h>
int ds_no_downloads(void) {
    int prior = getiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES, IOPOL_SCOPE_THREAD);
    if (prior < 0 || setiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES, IOPOL_SCOPE_THREAD, IOPOL_MATERIALIZE_DATALESS_FILES_OFF) < 0) return -1;
    return prior;
}
void ds_restore_policy(int prior) {
    setiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES, IOPOL_SCOPE_THREAD, prior);
}
