# Hotwire Native, ML Kit, CameraX, OkHttp, WorkManager and kotlinx.serialization ship their
# own consumer rules. App-specific rules:

# Hotwire reads @HotwireDestinationDeepLink from registered fragment destinations by reflection
# and instantiates them by class name.
-keepattributes RuntimeVisibleAnnotations
-keep class ca.bunker41.magpie.web.MagpieWebFragment { *; }

# WorkManager instantiates workers reflectively by class name.
-keep class ca.bunker41.magpie.offline.ReplayWorker { <init>(...); }
