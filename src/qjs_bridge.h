#ifndef WD_QJS_BRIDGE_H
#define WD_QJS_BRIDGE_H

#include <stddef.h>

typedef struct WdVm WdVm;

WdVm *wd_vm_create(const char *bundle_js, size_t bundle_len, char **err_out);
int wd_vm_add_skin(WdVm *vm, const char *skin_js, size_t skin_len, char **err_out);
char *wd_vm_render(WdVm *vm, const char *input_js, size_t input_len, size_t *out_len, char **err_out);
void wd_vm_destroy(WdVm *vm);
void wd_free(void *ptr);

#endif
