use aurora_core::preview_json;
use jni::errors::Result;
use jni::objects::{JClass, JString};
use jni::sys::jstring;
use jni::JNIEnv;
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::ptr;

fn preview(env: &mut JNIEnv<'_>, path: JString<'_>) -> Result<jstring> {
    let path: Option<String> = if path.is_null() {
        None
    } else {
        Some(env.get_string(&path)?.into())
    };
    let json = preview_json(path.as_deref());
    Ok(env.new_string(json)?.into_raw())
}

/// com.smashsus.aurora.MainActivity.static native String preview(String path)
#[no_mangle]
pub extern "system" fn Java_com_smashsus_aurora_MainActivity_preview(
    mut env: JNIEnv<'_>,
    _class: JClass<'_>,
    path: JString<'_>,
) -> jstring {
    let message = match catch_unwind(AssertUnwindSafe(|| preview(&mut env, path))) {
        Ok(Ok(value)) => return value,
        Ok(Err(_)) => "JNI string conversion failed",
        Err(_) => "Native preview failed",
    };
    // Preserve any pending VM exception (notably OutOfMemoryError).
    if matches!(env.exception_check(), Ok(false)) {
        let _ = env.throw_new("java/lang/RuntimeException", message);
    }
    ptr::null_mut()
}
