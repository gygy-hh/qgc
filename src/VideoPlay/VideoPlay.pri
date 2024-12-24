#LIBS += -L$$PWD/ffmpeg4-3-1/lib/ -lavcodec -lavfilter -lavformat -lswscale -lavutil -lswresample -lavdevice
#INCLUDEPATH += $$PWD/ffmpeg4-3-1/include
#DEPENDPATH += $$PWD/ffmpeg4-3-1/include

#LinuxBuild {
#    message("VideoPlay LinuxBuild")
#    FFMPEG_NAME = ffmpeg4-3-6_Linux

#} else:WindowsBuild {
#    message("VideoPlay WindowsBuild")
#    FFMPEG_NAME = ffmpeg4-3-1

#    DESTDIR_WIN = $$replace(DESTDIR, "/", "\\")

#    FFMPEG_DIR = $$PWD/ffmpeg4-3-1
#    message($$FFMPEG_DIR)

#    # Copy dependencies
#    QMAKE_POST_LINK += $$escape_expand(\\n) xcopy \"$$FFMPEG_DIR\\bin\*.dll\" \"$$DESTDIR_WIN\" /S/Y $$escape_expand(\\n)
#}

#HEADERS += \
#    $$PWD/displayvideo.h \
#    $$PWD/readthread.h \
#    $$PWD/videoHead.h \
#    $$PWD/videodecode.h

#SOURCES += \
#    $$PWD/displayvideo.cpp \
#    $$PWD/readthread.cpp \
#    $$PWD/videodecode.cpp


linux | win32 {
    linux {
        message("FFmpeg VideoPlay LinuxBuild")
        FFMPEG_NAME = ffmpeg4-3-6_Linux
    }
    win32 {
        message("FFmpeg VideoPlay WindowsBuild")
        FFMPEG_NAME = ffmpeg4-3-1

        DESTDIR_WIN = $$replace(DESTDIR, "/", "\\")
        message($$DESTDIR_WIN)

        # Copy dependencies
        COPY_FILE_LIST = \
            $$PWD\\$$FFMPEG_NAME\\bin\\avcodec-58.dll \
            $$PWD\\$$FFMPEG_NAME\\bin\\avdevice-58.dll \
            $$PWD\\$$FFMPEG_NAME\\bin\\avfilter-7.dll \
            $$PWD\\$$FFMPEG_NAME\\bin\\avformat-58.dll \
            $$PWD\\$$FFMPEG_NAME\\bin\\avutil-56.dll \
            $$PWD\\$$FFMPEG_NAME\\bin\\postproc-55.dll \
            $$PWD\\$$FFMPEG_NAME\\bin\\swresample-3.dll \
            $$PWD\\$$FFMPEG_NAME\\bin\\swscale-5.dll

        for(COPY_FILE, COPY_FILE_LIST) {
            QMAKE_POST_LINK += $$escape_expand(\\n) $$QMAKE_COPY \"$$COPY_FILE\" \"$$DESTDIR_WIN\"
        }
    }

    LIBS += -L$$PWD/$$FFMPEG_NAME/lib/ -lavcodec -lavfilter -lavformat -lswscale -lavutil -lswresample -lavdevice
    INCLUDEPATH += $$PWD/$$FFMPEG_NAME/include
    DEPENDPATH += $$PWD/$$FFMPEG_NAME/include

    HEADERS += \
        $$PWD/displayvideo.h \
        $$PWD/readthread.h \
        $$PWD/videoHead.h \
        $$PWD/videodecode.h

    SOURCES += \
        $$PWD/displayvideo.cpp \
        $$PWD/readthread.cpp \
        $$PWD/videodecode.cpp
}

