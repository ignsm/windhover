#ifndef GLASSES_BRIDGE_H
#define GLASSES_BRIDGE_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    float px, py, pz;
    float qw, qx, qy, qz;
    int status;
    int rc;
} WHPose;

typedef struct {
    uint64_t imuCount;
    double imuRate;
    float gyro[3];
    float gyroBias[3];
    float angularSpeed;
} WHImuState;

typedef void* WHHandle;

const char* wh_sdk_version(void);
int wh_product_supported(int productId);

WHHandle wh_open(int productId, int is6dof, const char* cacheDir,
                 int* rc, char* firmware, int firmwareCapacity);

int wh_pose(WHHandle handle, double predictSeconds, WHPose* out);

void wh_imu_state(WHImuState* out);

int wh_gyro_history(float* out, int capacity);

int wh_camera_ids(int productID, int* vendorID, int* cameraProductID);

int wh_level(WHHandle handle, int kind);
int wh_level_max(WHHandle handle, int kind);
int wh_set_level(WHHandle handle, int kind, int level);

void wh_close(WHHandle handle);

#ifdef __cplusplus
}
#endif

#endif
