allprojects {
    repositories {
        // Движок Flutter (io.flutter) лежит только в своём репозитории, который
        // добавляет плагин Flutter. Не спрашиваем его у Google и Maven Central:
        // Maven Central при нагрузке отвечает 429, и сборка падала на этом.
        google { content { excludeGroupByRegex("io\\.flutter.*") } }
        mavenCentral { content { excludeGroupByRegex("io\\.flutter.*") } }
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
