import QtQuick                  2.12
import QtQuick.Controls         2.4
import QtQuick.Dialogs          1.3
import QtQuick.Layouts          1.12
import Qt.labs.settings 1.0

import QGroundControl                           1.0
import QGroundControl.ScreenTools               1.0
import QGroundControl.Controls                  1.0
import QGroundControl.Palette                   1.0
import QGroundControl.Vehicle                   1.0
import QGroundControl.FlightMap                 1.0
import QGroundControl.FlightDisplay             1.0

import QGroundControl.Controllers   1.0

Rectangle {
    id:root
    color: qgcPal.toolbarBackground

    // 默认加载6个视频窗口
    property int multiVideoType: 6

    DeadMouseArea {
        anchors.fill: parent
    }

    QGCPalette { id: qgcPal }

    VideoListAddress {
        id:videoAddress
        width: parent.width * 0.15
        height: parent.height
        z:videoPlayPage.z+2
        visible: !globals.video_carousel
    }

    Timer {
        running: true
        interval: 150
        repeat: true
        onTriggered: {
            if(videoPlayPage.controlVehicle) {
                if(joystick.xAxis || joystick.yAxis)
                {
                    videoPlayPage.controlVehicle.setCameraPodControl(4,joystick.xAxis,joystick.yAxis)

                }
                if(joystick.stopFlag){
                    videoPlayPage.controlVehicle.setCameraPodControl(5,0,0)
                    joystick.stopFlag = false
                }
            }
        }
    }

    SplitView {
        id: videoPlayPage
        height: parent.height - splitButtonPage.height
        anchors.left: videoAddress.right
        anchors.right: ptzControl.left
        anchors.rightMargin: 2
        model: [2, 3, 6]
        SplitELement {}
        SplitELement {}
        SplitELement {}
        SplitELement {}
        SplitELement {}
        SplitELement {}

        onModelChanged: {
            // 切换窗口数量时，重置index为0
            if(videoPlayPage.contentChildren.length === 0)
                return

            var child = videoPlayPage.contentChildren[0];
            child.root.index = 0
        }
        Component.onCompleted: {
            videoPlayPage.model = [3, 3, 6]
            videoPlayPage.resetData(6)
            videoPlayPage.setData(0, 2, 2)
            videoPlayPage.updateData()
        }
    }

    // Timer {
    //     id: carousel_play_timer
    //     running: false
    //     interval: isFirst ? 100 : intervalTime // 第一次立马播放，之后按照轮播时间进行切换
    //     repeat: true

    //     property int intervalTime: 3000 // 轮播间隔时间
    //     property bool isFirst: true
    //     property int playIndex: 0 // 从0开始播放

    //     function play() {
    //         isFirst = true
    //         playIndex = 0
    //         carousel_play_timer.start()
    //     }
    //     onTriggered: {
    //         isFirst = false

    //         //console.log("总视频框数量:", multiVideoType)
    //         if(playIndex+1 > multiVideoType) {
    //             playIndex = 0
    //         }

    //         for (var i = 0; i < multiVideoType; i++) {
    //             if(multiVideoType > videoPlayPage.contentChildren.length) {
    //                 console.log("Error: 视频窗口数量异常！multiVideoType:", multiVideoType,
    //                             "videoPlayPage.contentChildren.length:", videoPlayPage.contentChildren.length)
    //                 return
    //             }

    //             var child = videoPlayPage.contentChildren[i];
    //             //console.log(`检查子项: Index ${i}, Instance: ${child}`);
    //             //console.log("Index", i, "child:", child, child.root, child.root.fullscreen)

    //             // 设置指定 playIndex 窗口全屏
    //             if(child.root && i === playIndex) {
    //                 child.root.index = i
    //                 child.root.fullscreen = true
    //             }
    //         }

    //         // 更新播放索引
    //         playIndex = (playIndex + 1)
    //     }
    // }

    /***
      * 轮播模块
      */
    Timer {
        id: carousel_play_timer
        running: false
        interval: isQuickPlay ? 100 : intervalTime // 第一次立马播放，之后按照轮播时间进行切换
        repeat: true

        property int intervalTime: 3000 // 轮播间隔时间
        property bool isQuickPlay: true
        property int playIndex: 0 // 从0开始播放

        function play() {
            isQuickPlay = true
            playIndex = 0
            carousel_play_timer.start()
        }
        onTriggered: {
            isQuickPlay = false

            //console.log("总视频框数量:", multiVideoType)
            if(playIndex+1 > multiVideoType) {
                playIndex = 0
            }

            for (var i = 0; i < multiVideoType; i++) {
                if(multiVideoType > videoPlayPage.contentChildren.length) {
                    console.log("Error: 视频窗口数量异常！multiVideoType:", multiVideoType,
                                "videoPlayPage.contentChildren.length:", videoPlayPage.contentChildren.length)
                    return
                }

                var child = videoPlayPage.contentChildren[i];
                //console.log(`检查子项: Index ${i}, Instance: ${child}`);
                //console.log("Index", i, "child:", child, child.root, child.root.fullscreen)

                // 设置指定 playIndex 窗口全屏
                if(child.root && i === playIndex) {
                    //console.log("[此视频窗口是否解码成功]", playIndex, child.isDecoding)
                    // 跳过未成功解码的窗口
                    if(!child.isDecoding) {
                        isQuickPlay = true
                        continue
                    }

                    child.root.index = i
                    child.root.fullscreen = true
                }
            }

            // 更新播放索引
            playIndex = (playIndex + 1)
        }
    }

    QGCCheckBox {
        anchors.right:      parent.right
        anchors.bottom:     parent.bottom
        anchors.margins:    20
        checked:            globals.video_carousel
        text:               checked ? "退出轮播" :  "开启轮播"
        onClicked: {
            globals.video_carousel = checked

            // 开启轮播
            if(globals.video_carousel) {
                carousel_play_timer.play()
            }
            // 关闭轮播
            else {
                carousel_play_timer.stop()
            }
        }
    }

    Rectangle {
        color: qgcPal.text
        width: 1
        height: parent.height
        anchors.left: videoPlayPage.right
        visible: false
    }

   ColumnLayout {
        id:ptzControl
        anchors.right: parent.right
        width:parent.width * 0.15
        //visible: false
        VideoJoystick {
            id:joystick
            Layout.alignment: Qt.AlignHCenter
            width:                  120
            height:                 120
            imageHeight:            30
            onUpClicked: {
                videoPlayPage.controlVehicle.setCameraPodControl(4,0,0.5)
            }
            onDownClicked: {
                videoPlayPage.controlVehicle.setCameraPodControl(4,0,-0.5)
            }
            onLeftClicked: {
                videoPlayPage.controlVehicle.setCameraPodControl(4,-0.5,0)
            }
            onRightClicked: {
                videoPlayPage.controlVehicle.setCameraPodControl(4,0.5,0)
            }
            onStopClicked: {
                videoPlayPage.controlVehicle.setCameraPodControl(5,0,0)
            }
        }
    }

    // 窗口数量切换
    Item {
        id: splitButtonPage
        anchors.bottom: parent.bottom
        width: parent.width
        height: 40
        RowLayout {
            height: parent.height
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !carousel_play_timer.running
            PicButton {
                Layout.fillHeight:  true
                Layout.preferredWidth:height
                iconSource: entered ? "qrc:/qmlimages/VideoPlay/PlayScreen/Single2.png" : "qrc:/qmlimages/VideoPlay/PlayScreen/Single.png"
                onClicked: {
                    multiVideoType = 1

                    videoPlayPage.model = [1, 1, 1]
                    videoPlayPage.resetData(1)
                    videoPlayPage.updateData()
                }
            }

            PicButton {
                Layout.fillHeight:  true
                Layout.preferredWidth:height
                iconSource: entered ? "qrc:/qmlimages/VideoPlay/PlayScreen/Two2.png" : "qrc:/qmlimages/VideoPlay/PlayScreen/Two.png"
                onClicked: {
                    multiVideoType = 2

                    videoPlayPage.model = [1, 2, 2]
                    videoPlayPage.resetData(2)
                    videoPlayPage.updateData()
                }
            }

            PicButton {
                Layout.fillHeight:  true
                Layout.preferredWidth:height
                iconSource: entered ? "qrc:/qmlimages/VideoPlay/PlayScreen/Four2.png" : "qrc:/qmlimages/VideoPlay/PlayScreen/Four.png"
                onClicked: {
                    multiVideoType = 4

                    videoPlayPage.model = [2, 2, 4]
                    videoPlayPage.resetData(4)
                    videoPlayPage.updateData()
                }
            }
            PicButton {
                Layout.fillHeight:  true
                Layout.preferredWidth:height
                iconSource: entered ? "qrc:/qmlimages/VideoPlay/PlayScreen/Six2.png" : "qrc:/qmlimages/VideoPlay/PlayScreen/Six.png"
                onClicked: {
                    multiVideoType = 6

                    videoPlayPage.model = [3, 3, 6]
                    videoPlayPage.resetData(6)
                    videoPlayPage.setData(0, 2, 2)
                    videoPlayPage.updateData()
                }
            }
            PicButton {
                Layout.fillHeight:  true
                Layout.preferredWidth:height
                iconSource: entered ? "qrc:/qmlimages/VideoPlay/PlayScreen/Eight2.png" : "qrc:/qmlimages/VideoPlay/PlayScreen/Eight.png"
                onClicked: {
                    multiVideoType = 8

                    videoPlayPage.model = [4, 4, 8]
                    videoPlayPage.resetData(8)
                    videoPlayPage.setData(0, 3, 3)
                    videoPlayPage.updateData()
                }
            }
            PicButton {
                Layout.fillHeight:  true
                Layout.preferredWidth:height
                iconSource: entered ?"qrc:/qmlimages/VideoPlay/PlayScreen/Nine2.png" : "qrc:/qmlimages/VideoPlay/PlayScreen/Nine.png"
                onClicked: {
                    multiVideoType = 9

                    videoPlayPage.model = [3, 3, 9]
                    videoPlayPage.resetData(9)
                    videoPlayPage.updateData()
                }
            }

            PicButton {
                Layout.fillHeight:  true
                Layout.preferredWidth:height
                iconSource: entered ? "qrc:/qmlimages/VideoPlay/PlayScreen/Sixteen2.png" : "qrc:/qmlimages/VideoPlay/PlayScreen/Sixteen.png"
                onClicked: {
                    multiVideoType = 16

                    videoPlayPage.model = [4, 4, 16]
                    videoPlayPage.resetData(16)
                    videoPlayPage.updateData()
                }
            }
            PicButton {
                Layout.fillHeight:  true
                Layout.preferredWidth:height
                iconSource: entered ? "qrc:/qmlimages/VideoPlay/PlayScreen/TwentyFive2.png" : "qrc:/qmlimages/VideoPlay/PlayScreen/TwentyFive.png"
                onClicked: {
                    multiVideoType = 25

                    videoPlayPage.model = [5, 5, 25]
                    videoPlayPage.resetData(25)
                    videoPlayPage.updateData()
                }
            }
            PicButton {
                Layout.fillHeight:  true
                Layout.preferredWidth:height
                iconSource: entered ? "qrc:/qmlimages/VideoPlay/PlayScreen/ThirtySix2.png" : "qrc:/qmlimages/VideoPlay/PlayScreen/ThirtySix.png"
                onClicked: {
                    multiVideoType = 36

                    videoPlayPage.model = [6, 6, 36]
                    videoPlayPage.resetData(36)
                    videoPlayPage.updateData()
                }
            }
            PicButton {
                Layout.fillHeight:  true
                Layout.preferredWidth:height
                iconSource: entered ? "qrc:/qmlimages/VideoPlay/PlayScreen/SixtyFour2.png" : "qrc:/qmlimages/VideoPlay/PlayScreen/SixtyFour.png"
                onClicked: {
                    multiVideoType = 64

                    videoPlayPage.model = [8, 8, 64]
                    videoPlayPage.resetData(64)
                    videoPlayPage.updateData()
                }
            }
        }
    }

    Component {
        id:loadIndicator
        Item {
            id: control
            //item圆圈个数
            property int itemCount: 4
            //item圆圈直径
            property int itemSize: 20
            //item圆圈颜色
            property color itemColor: "green"
            //转一次时长
            property int duration: 3000
            //
            property bool running: visible

            implicitHeight: 160
            implicitWidth: 160

            Item{
                id: content
                anchors.fill: parent
                anchors.margins: 5

                Repeater{
                    id: repeater
                    model: control.itemCount

                    //长方形wrapper用来旋转
                    Item{
                        id: wrapper
                        width: control.itemSize
                        height: content.height
                        x: content.width/2-width/2
                        //todo 目前角度是设定死的，可以根据直径算
                        rotation: -index*20

                        //动画序列，根据顺序做了间隔
                        SequentialAnimation {
                            running: control.running
                            loops: Animation.Infinite
                            NumberAnimation{
                                duration: index*100
                            }
                            ParallelAnimation{
                                RotationAnimation{
                                    target: wrapper
                                    from: -index*20
                                    to: 360-index*20
                                    duration: control.duration
                                    easing.type: Easing.OutCubic
                                }
                                SequentialAnimation{
                                    NumberAnimation{
                                        target: item
                                        property: "opacity"
                                        from: 0
                                        to: 1
                                        duration: control.duration*1/8
                                    }
                                    NumberAnimation{
                                        duration: control.duration*3/4
                                    }
                                }
                            }
                            NumberAnimation{
                                duration: (control.itemCount-index)*100
                            }
                        }

                        //小圆圈
                        Rectangle{
                            id: item
                            height: control.itemSize
                            width: height
                            radius: height/2
                            color: control.itemColor
                        }
                    }
                }
            }
        }
    }


}
