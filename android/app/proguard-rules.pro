# RarInspector elige el mensaje de error según el nombre de la excepción de junrar,
# así que R8 no debe renombrar ni fusionar estas clases.
-keep class com.github.junrar.exception.** { *; }
