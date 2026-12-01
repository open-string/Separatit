#pragma once
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct SMVST SMVST;

// Plug-in lifecycle and editor calls are made on the main thread. Processing uses
// the output device thread and must stop before the instance is destroyed.
SMVST* sm_vst_open(const char* path, const char* classID, double rate, char* error, int errorSize);
void sm_vst_close(SMVST* plugin);
void sm_vst_process(SMVST* plugin, const uint32_t* midi, int midiCount, float* left, float* right, int frames);
void* sm_vst_editor_view(SMVST* plugin);
void sm_vst_remove_editor(SMVST* plugin);
// Returns a retained NSView for an AU v2 plug-in, or NULL.
void* sm_au_editor_view(void* audioUnit);

// Entry point used by the isolated discovery executable.
int sm_vst_probe(const char* path, const char* resultPath);

#ifdef __cplusplus
}
#endif
