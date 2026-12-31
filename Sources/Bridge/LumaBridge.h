#ifndef LUMA_BRIDGE_H
#define LUMA_BRIDGE_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    float px, py, pz;
    float qw, qx, qy, qz;
    int status;
    int rc;
} LAPose;

typedef struct {
    uint64_t imuCount;
    double imuRate;
    float gyro[3];
    float gyroBias[3];
    float angularSpeed;
} LAImuState;

typedef void* LAHandle;

const char* la_sdk_version(void);
int la_product_supported(int productId);

LAHandle la_open(int productId, int is6dof, const char* cacheDir,
                 int* rc, char* firmware, int firmwareCapacity);

int la_pose(LAHandle handle, double predictSeconds, LAPose* out);

void la_imu_state(LAImuState* out);

int la_gyro_history(float* out, int capacity);

int la_camera_ids(int productID, int* vendorID, int* cameraProductID);

void la_close(LAHandle handle);

#ifdef __cplusplus
}
#endif

#endif
