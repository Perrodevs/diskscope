#pragma once
#include <fts.h>
#include <sqlite3.h>
#include <sys/stat.h>
FTS *ds_walk(const char *path);
int ds_bind(sqlite3_stmt *s,int i,const char *value);
int ds_hash_open(const char *path);
int ds_no_downloads(void);
void ds_restore_policy(int prior);
