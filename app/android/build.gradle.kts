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

// The lint of these tools crashes on this plugin (List.removeLast, missing in
// Java 17). Everything else is still checked.
subprojects {
    if (name == "webview_flutter_android") {
        tasks.matching { it.name.startsWith("lintVitalAnalyze") }.configureEach { enabled = false }
    }
}
