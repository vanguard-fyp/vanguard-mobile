allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

// Control agora sdk 37 config
subprojects {
    if (project.state.executed) {
        configureAndroidExtension(project)
    } else {
        project.afterEvaluate {
            configureAndroidExtension(project)
        }
    }
}

fun configureAndroidExtension(project: Project) {
    project.extensions.findByType(com.android.build.gradle.BaseExtension::class.java)?.apply {
        compileSdkVersion(37)
    }
}

