#include "qjs_bridge.h"
#include "quickjs.h"

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define WD_MEMORY_LIMIT (64 * 1024 * 1024)
#define WD_STACK_SIZE   (2 * 1024 * 1024)
#define WD_MAX_TICKS    500000

struct WdVm {
    JSRuntime *rt;
    JSContext *ctx;
    uint64_t ticks;
};

static int wd_interrupt_handler(JSContext *ctx, void *opaque) {
    (void)ctx;
    WdVm *vm = (WdVm *)opaque;
    if (++vm->ticks > WD_MAX_TICKS) {
        return 1;
    }
    return 0;
}

static char *dup_str(const char *s, size_t len) {
    char *out = (char *)malloc(len + 1);
    if (!out) return NULL;
    memcpy(out, s, len);
    out[len] = '\0';
    return out;
}

static void capture_exception(JSContext *ctx, char **err_out) {
    if (!err_out) return;
    JSValue exc = JS_GetException(ctx);
    const char *msg = JS_ToCString(ctx, exc);
    if (msg) {
        *err_out = dup_str(msg, strlen(msg));
        JS_FreeCString(ctx, msg);
    } else {
        *err_out = dup_str("JavaScript exception", 20);
    }
    JS_FreeValue(ctx, exc);
}

WdVm *wd_vm_create(const char *bundle_js, size_t bundle_len, char **err_out) {
    if (err_out) *err_out = NULL;

    WdVm *vm = (WdVm *)calloc(1, sizeof(WdVm));
    if (!vm) {
        if (err_out) *err_out = dup_str("Out of memory", 13);
        return NULL;
    }

    vm->rt = JS_NewRuntime();
    if (!vm->rt) {
        free(vm);
        if (err_out) *err_out = dup_str("JS_NewRuntime failed", 20);
        return NULL;
    }

    JS_SetMemoryLimit(vm->rt, WD_MEMORY_LIMIT);
    JS_SetMaxStackSize(vm->rt, WD_STACK_SIZE);
    JS_SetInterruptHandler(vm->rt, wd_interrupt_handler, vm);

    vm->ctx = JS_NewContext(vm->rt);
    if (!vm->ctx) {
        JS_FreeRuntime(vm->rt);
        free(vm);
        if (err_out) *err_out = dup_str("JS_NewContext failed", 20);
        return NULL;
    }

    vm->ticks = 0;
    JSValue val = JS_Eval(vm->ctx, bundle_js, bundle_len, "<wavedrom.bundle.js>", JS_EVAL_TYPE_GLOBAL);
    if (JS_IsException(val)) {
        capture_exception(vm->ctx, err_out);
        JS_FreeValue(vm->ctx, val);
        wd_vm_destroy(vm);
        return NULL;
    }
    JS_FreeValue(vm->ctx, val);
    return vm;
}

int wd_vm_add_skin(WdVm *vm, const char *skin_js, size_t skin_len, char **err_out) {
    if (err_out) *err_out = NULL;
    vm->ticks = 0;

    JSValue global = JS_GetGlobalObject(vm->ctx);
    JSValue fn = JS_GetPropertyStr(vm->ctx, global, "__wavedrom_add_skin");
    if (!JS_IsFunction(vm->ctx, fn)) {
        JS_FreeValue(vm->ctx, fn);
        JS_FreeValue(vm->ctx, global);
        if (err_out) *err_out = dup_str("Missing __wavedrom_add_skin", 27);
        return 0;
    }

    JSValue arg = JS_NewStringLen(vm->ctx, skin_js, skin_len);
    JSValue res = JS_Call(vm->ctx, fn, global, 1, &arg);
    JS_FreeValue(vm->ctx, arg);
    JS_FreeValue(vm->ctx, fn);
    JS_FreeValue(vm->ctx, global);

    if (JS_IsException(res)) {
        capture_exception(vm->ctx, err_out);
        JS_FreeValue(vm->ctx, res);
        return 0;
    }

    JS_FreeValue(vm->ctx, res);
    return 1;
}

char *wd_vm_render(WdVm *vm, const char *input_js, size_t input_len, size_t *out_len, char **err_out) {
    if (err_out) *err_out = NULL;
    if (out_len) *out_len = 0;

    vm->ticks = 0;

    JSValue global = JS_GetGlobalObject(vm->ctx);
    JSValue fn = JS_GetPropertyStr(vm->ctx, global, "__wavedrom_render");
    if (!JS_IsFunction(vm->ctx, fn)) {
        JS_FreeValue(vm->ctx, fn);
        JS_FreeValue(vm->ctx, global);
        if (err_out) *err_out = dup_str("Missing __wavedrom_render", 25);
        return NULL;
    }

    JSValue arg = JS_NewStringLen(vm->ctx, input_js, input_len);
    JSValue res = JS_Call(vm->ctx, fn, global, 1, &arg);
    JS_FreeValue(vm->ctx, arg);
    JS_FreeValue(vm->ctx, fn);
    JS_FreeValue(vm->ctx, global);

    if (JS_IsException(res)) {
        capture_exception(vm->ctx, err_out);
        JS_FreeValue(vm->ctx, res);
        return NULL;
    }

    size_t len = 0;
    const char *str = JS_ToCStringLen(vm->ctx, &len, res);
    if (!str) {
        capture_exception(vm->ctx, err_out);
        JS_FreeValue(vm->ctx, res);
        return NULL;
    }

    char *copy = dup_str(str, len);
    JS_FreeCString(vm->ctx, str);
    JS_FreeValue(vm->ctx, res);

    if (!copy) {
        if (err_out) *err_out = dup_str("Out of memory", 13);
        return NULL;
    }

    if (out_len) *out_len = len;
    return copy;
}

void wd_vm_destroy(WdVm *vm) {
    if (!vm) return;
    if (vm->ctx) JS_FreeContext(vm->ctx);
    if (vm->rt) JS_FreeRuntime(vm->rt);
    free(vm);
}

void wd_free(void *ptr) {
    free(ptr);
}
