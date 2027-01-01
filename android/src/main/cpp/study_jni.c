#include <jni.h>
#include "AustStudy.h"

JNIEXPORT jdoubleArray JNICALL
Java_com_nanqiao_aust_helper_StudyNative_summarize(JNIEnv *env, jobject self, jdoubleArray pairs) {
    jsize length = (*env)->GetArrayLength(env, pairs);
    jdouble *data = (*env)->GetDoubleArrayElements(env, pairs, NULL);
    if (!data) return NULL;

    AustScoreSummary result = aust_summarize(data, (size_t)length);
    (*env)->ReleaseDoubleArrayElements(env, pairs, data, JNI_ABORT);
    jdouble values[] = {result.credits, result.weighted_gpa};
    jdoubleArray output = (*env)->NewDoubleArray(env, 2);
    if (output) (*env)->SetDoubleArrayRegion(env, output, 0, 2, values);
    return output;
}

JNIEXPORT jboolean JNICALL
Java_com_nanqiao_aust_helper_StudyNative_roomWindows(JNIEnv *env, jobject self, jcharArray cells, jint periods) {
    jsize length = (*env)->GetArrayLength(env, cells);
    jchar *data = (*env)->GetCharArrayElements(env, cells, NULL);
    if (!data) return JNI_FALSE;

    bool ok = aust_room_windows(data, (size_t)length, (size_t)periods);
    (*env)->ReleaseCharArrayElements(env, cells, data, ok ? 0 : JNI_ABORT);
    return ok ? JNI_TRUE : JNI_FALSE;
}
