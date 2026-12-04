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
