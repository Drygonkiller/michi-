# Older transitive Room libraries keep database class names but omit members.
# Current R8 no longer implicitly keeps their default constructors. Room uses
# reflection to instantiate the implementation, including WorkManager's startup
# database, so removing that constructor crashes before Flutter can start.
# Upstream fix: androidx commit e4765e38e27a3f4d86188b996df97a52403dff46.
-keep class * extends androidx.room.RoomDatabase {
    void <init>();
}
