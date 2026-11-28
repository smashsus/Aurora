#ifndef AURORA_CORE_H
#define AURORA_CORE_H

#ifdef __cplusplus
extern "C" {
#endif

/* Synchronous. Pass a NUL-terminated UTF-8 filesystem path, not a file URL.
 * Returns owned UTF-8 JSON, including on input or parse errors:
 * {"title":string,"rows":string[][],"truncated":bool,"error"?:string}.
 * CSV keeps its first record; Excel previews the first sheet's used range.
 * Limits: 100 rows, 32 cells per row. Copy the result before freeing it.
 */
char *aurora_preview(const char *path);

/* Accepts NULL, or an unmodified result from aurora_preview exactly once. */
void aurora_free(char *value);

#ifdef __cplusplus
}
#endif
#endif
