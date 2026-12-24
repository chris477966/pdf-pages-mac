// Public libarchive functions supplied by macOS. Archives are processed in memory.
#include <stdint.h>
#include <stddef.h>
typedef struct archive archive;
typedef struct archive_entry archive_entry;
archive *archive_read_new(void);
int archive_read_support_format_zip(archive *);
int archive_read_open_memory(archive *, const void *, size_t);
int archive_read_next_header(archive *,archive_entry **);
const char *archive_entry_pathname(archive_entry *);
int64_t archive_entry_size(archive_entry *);
long archive_read_data(archive *,void *,size_t);
int archive_read_free(archive *);
archive *archive_write_new(void);
int archive_write_set_format_zip(archive *);
int archive_write_open_memory(archive *,void *,size_t,size_t *);
archive_entry *archive_entry_new(void);
void archive_entry_set_pathname(archive_entry *,const char *);
void archive_entry_set_size(archive_entry *,int64_t);
void archive_entry_set_filetype(archive_entry *,unsigned int);
int archive_write_header(archive *,archive_entry *);
long archive_write_data(archive *,const void *,size_t);
void archive_entry_free(archive_entry *);
int archive_write_close(archive *);
int archive_write_free(archive *);
