#ifndef SEPARATIT_FEEDBACK_CANCELLER_H
#define SEPARATIT_FEEDBACK_CANCELLER_H

#ifdef __cplusplus
extern "C" {
#endif

typedef struct sm_afc sm_afc;

// One instance per microphone route. Allocate and destroy it off the audio thread.
sm_afc* sm_afc_open(int sample_rate, int stereo_speakers);
void sm_afc_close(sm_afc* afc);

// Cancel speaker leakage from a mono microphone, mix it into playback, and remember the
// actual clipped speaker signal. Strides are in samples. Right may be null for mono.
// Short or missing microphone input is silent for the rest of the output buffer.
// Returns the peak of the processed mic after gain. No allocation or added buffering.
float sm_afc_mix(sm_afc* afc, const float* input, int input_frames, int input_stride,
                 float* left, int left_stride, float* right, int right_stride,
                 int frames, float* gain, float target_gain);

// Apply one master gain per output frame before clipping and saving the speaker reference.
float sm_afc_mix_master(sm_afc* afc, const float* input, int input_frames, int input_stride,
                        float* left, int left_stride, float* right, int right_stride,
                        int frames, float* gain, float target_gain, const float* master);

// First ADC and DAC frames in the same device sample clock. Pass NAN for an
// unavailable timestamp. Callback arrival time is not a device timestamp.
float sm_afc_mix_timed(sm_afc* afc, double input_time, double output_time,
                       const float* input, int input_frames, int input_stride,
                       float* left, int left_stride, float* right, int right_stride,
                       int frames, float* gain, float target_gain);

enum { SM_AFC_NO_INPUT = -2, SM_AFC_ALIGNING = -1 };
// Lock-free snapshot. Nonnegative values are measured mic power reduction in dB
// over a recent window, before monitor gain. Zero also covers a quiet input.
int sm_afc_status(const sm_afc* afc);

#ifdef __cplusplus
}
#endif

#endif
