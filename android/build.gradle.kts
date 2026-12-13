// 国内网络访问 maven.google.com 很慢，本地构建优先走阿里云镜像；
// 但 GitHub Actions 的服务器在海外，走阿里云反而更慢更不稳（报
// "Gradle threw an error while downloading artifacts from the network"），
// 所以 CI 环境下用官方源。
val isCi = System.getenv("CI") == "true"

allprojects {
    repositories {
        if (!isCi) {
            maven { url = uri("https://maven.aliyun.com/repository/google") }
            maven { url = uri("https://maven.aliyun.com/repository/public") }
        }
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
