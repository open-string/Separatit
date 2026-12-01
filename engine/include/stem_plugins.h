#pragma once
#include <stdint.h>

#if defined(_WIN32)
#define SM_EXPORT __declspec(dllexport)
#else
#define SM_EXPORT
#endif

#ifdef __cplusplus
extern "C" {
#endif

typedef struct SMVST SMVST;

// Plug-in lifecycle and editor calls are made on the main thread. Processing uses
// the output device thread and must stop before the instance is destroyed.
SM_EXPORT SMVST* sm_vst_open(const char* path, const char* classID, double rate, char* error, int errorSize);
SM_EXPORT void sm_vst_close(SMVST* plugin);
SM_EXPORT void sm_vst_process(SMVST* plugin, const uint32_t* midi, int midiCount, float* left, float* right, int frames);
SM_EXPORT void sm_vst_remove_editor(SMVST* plugin);
#if defined(_WIN32)
// Attach a native plugin editor to a host-owned HWND.
SM_EXPORT void* sm_vst_editor_window(SMVST* plugin, void* parent);
#else
void* sm_vst_editor_view(SMVST* plugin);
// Returns a retained NSView for an AU v2 plug-in, or NULL.
void* sm_au_editor_view(void* audioUnit);
#endif

// Entry point used by the isolated discovery executable.
SM_EXPORT int sm_vst_probe(const char* path, const char* resultPath);

#ifdef __cplusplus
}
#endif
