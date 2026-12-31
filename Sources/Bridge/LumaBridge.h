// Thin C layer over the VITURE XR Glasses SDK (libglasses).
// Keeps the 1 kHz IMU callback out of the Swift runtime and exposes
// plain structs that Swift can poll from the render thread.
#ifndef LUMA_BRIDGE_H
#define LUMA_BRIDGE_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    float px, py, pz;      // metres, OpenGL frame: x right, y up, z backward
    float qw, qx, qy, qz;  // head orientation in the same frame
    int status;            // 0 stable, 1 unstable (VIO still converging)
    int rc;                // SDK return code, 0 on success
} LAPose;

typedef struct {
    uint64_t imuCount;     // samples since open
    uint64_t vsyncCount;   // glasses vsync callbacks since open
    double imuTimestamp;   // SDK timestamp of the newest sample, seconds
    double imuRate;        // measured sample rate, Hz
    float gyro[3];         // newest raw gyro, rad/s
    float accel[3];        // newest raw accel, m/s^2
    float gyroBias[3];     // slow estimate of the gyro bias, rad/s
    float angularSpeed;    // bias-corrected, low-passed |gyro|, rad/s
} LAImuState;

typedef void* LAHandle;

const char* la_sdk_version(void);
int la_product_supported(int productId);

// Opens the glasses. is6dof: 1 = camera-based 6DoF, 0 = 3DoF.
// On failure returns NULL and writes the SDK code to *rc.
// firmware receives the glasses firmware string (may stay empty).
LAHandle la_open(int productId, int is6dof, const char* cacheDir,
                 int* rc, char* firmware, int firmwareCapacity);

// Samples the fused head pose. predictSeconds = 0 gives the current pose.
int la_pose(LAHandle handle, double predictSeconds, LAPose* out);

// Light recentre inside the SDK: position and yaw become the origin.
int la_reset_origin(LAHandle handle);

void la_imu_state(LAImuState* out);

// Copies up to `capacity` newest 100 Hz gyro-noise samples (rad/s RMS over
// each 10 ms block, bias removed), oldest first. Returns the count.
int la_gyro_history(float* out, int capacity);

// USB ids of the colour camera built into the glasses with `productID`.
// Returns 0 on success, -1 when the model has no such camera.
int la_camera_ids(int productID, int* vendorID, int* cameraProductID);

void la_close(LAHandle handle);

#ifdef __cplusplus
}
#endif

#endif
