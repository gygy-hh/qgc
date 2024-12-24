import QtQuick 2.3
import QtQuick.Controls 2.4
import QtQuick.Layouts 1.1
import QtQuick.Dialogs 1.0
import Qt.labs.settings 1.0
import QtQuick.Controls.Material 2.12
import QGroundControl                           1.0
import QGroundControl.ScreenTools               1.0
import QGroundControl.Controls                  1.0
import QGroundControl.CustomControls            1.0
import QGroundControl.IndustrialControls 1.0
import QGroundControl.Palette       1.0
Rectangle {
    id: control

    property var   vehicle : QGroundControl.multiVehicleManager.activeVehicle
    property bool isRecord: false
    property bool zoomflag: false
    property bool trceFlag :QGroundControl.settingsManager.flyViewSettings.cameraTrceFlagEnable.rawValue
    property bool localRecord: false

    property  var _curVideoPayler : videoplayer

    color:  Qt.lighter(qgcPal.toolbarBackground)
    radius:5

    visible: QGroundControl.settingsManager.videoSettings.videoWindow.rawValue

    property Item pipState: videoPipState
    QGCPipState {
        id:         videoPipState
        pipOverlay: _pipOverlay
        isDark:     true

        onWindowAboutToOpen: {
            QGroundControl.videoManager.stopVideo()
            videoStartDelay.start()
        }

        onWindowAboutToClose: {
            QGroundControl.videoManager.stopVideo()
            videoStartDelay.start()
        }

        onStateChanged: {
            if (pipState.state !== pipState.fullState) {
                QGroundControl.videoManager.fullScreen = false
            }
        }
    }

    QGCLabel {
        text: qsTr("Double-click to exit full screen")
        font.pointSize: ScreenTools.largeFontPointSize
        visible: QGroundControl.videoManager.fullScreen && flyViewVideoMouseArea.containsMouse
        anchors.centerIn: parent
    }

    DisplayVideo {
        id:videoplayer
        anchors.fill: parent
        onWaitProgress: {
            waitLoader.sourceComponent = loadIndicator
        }
        onSendPlayStart: {
            waitLoader.sourceComponent = undefined
        }
        onSendPlayError: {
            waitLoader.sourceComponent = undefined
        }

        //拖放区域
        DropArea {
            id: dropContainer
            anchors.fill: parent;
            //接受拖放处理
            onDropped: {
                if (drop.supportedActions == Qt.CopyAction){
                    vehicle =  QGroundControl.multiVehicleManager.getVehicleById(parseInt(drop.getDataAsString("text")))
                    if(vehicle)
                    {
                        videoplayer.strVideoPath = vehicle.playUrl
                        console.log(vehicle.playUrl)
                    }
                    else {
                        videoplayer.strVideoPath = drop.getDataAsString("text") //赋值拖放文本给新文本对象
                    }
                }
                videoplayer.open()
            }
        }
    }

    Loader {
        id:waitLoader
        anchors.centerIn: parent
    }

    QGCLabel {
        id:vechicleId
        x:10
        y:50
        text:qsTr("Vechicle:%1").arg(vehicle?vehicle.id:"-.-")
        font.bold: true
    }


    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: {

            if(mouse.button == Qt.LeftButton)
            {
                if(vehicle){
                     console.log("trceflag",trceFlag)
                    if(trceFlag)
                    {
                        vehicle.setCameraPodControl(20,mouse.x/parent.width,mouse.y/parent.height)
                    }else {

                        vehicle.setCameraPodControl(3,mouse.x/parent.width,mouse.y/parent.height)
                    }
                }
            }

            if(mouse.button == Qt.RightButton)
            {
                menu.open()
                menu.x = mouse.x
                menu.y = mouse.y
            }
        }
    }

    ColumnLayout {
        anchors.left:          parent.left
        anchors.verticalCenter: parent.verticalCenter

        QGCColoredImage {
            id:trce
            height:         ScreenTools.defaultFontPixelHeight * 1.5
            width:          ScreenTools.defaultFontPixelHeight * 1.5
            source:             "qrc:/qmlimages/autoFollowPodFlightMode.svg"
            fillMode:           Image.PreserveAspectFit
            sourceSize.height:  height
            color:qgcPal.buttonText
            MouseArea {
                anchors.fill:   parent
                onClicked:   {
                    vehicle.flightMode = vehicle.autoFollowPodFlightMode
                }
            }
        }

        QGCColoredImage {
            id:attack
            height:         ScreenTools.defaultFontPixelHeight * 1.5
            width:          ScreenTools.defaultFontPixelHeight * 1.5
            source:             "qrc:/qmlimages/startstrike.svg"
            fillMode:           Image.PreserveAspectFit
            sourceSize.height:  height
            color:qgcPal.buttonText
            MouseArea {
                anchors.fill:   parent
                onClicked:   {
                    unlockSlider.visible = true
                }
            }
        }

    }

    UnlockSlider {
        id: unlockSlider
        anchors.centerIn: parent
        visible: false
        hint: "滑动解锁"
        sourceLock: "qrc:/qmlimages/lock.svg"
        sourceUnlock: "qrc:/qmlimages/unlock.svg"
        onUnlock: {
            console.log("unlock")
            unlockSlider.visible = false
            vehicle.flightMode = vehicle.autoAttackFlightMode
        }
    }

    QGCColoredImage {
        id:closeVideo
        anchors.right:  parent.right
        anchors.top:    parent.top
        height:         ScreenTools.defaultFontPixelHeight
        width:          ScreenTools.defaultFontPixelHeight
        source:             "/qmlimages/closeVideo.svg"
        fillMode:           Image.PreserveAspectFit
        sourceSize.height:  height
        color:qgcPal.buttonText
        MouseArea {
            anchors.fill:   parent
            onClicked:   {
                videoplayer.close()
            }
        }
    }

    //Menu
    Menu {
        id:menu
        MenuItem {
            text: qsTr("open local file")
            onTriggered: {
                fileDialog.open()
            }
        }
        MenuItem {
            text:qsTr("input url")

            onTriggered: {
                urldialog.open()
            }

        }

        MenuItem {
            text:qsTr("photo")
        }

        MenuItem {
            text:qsTr("video")
            onTriggered: {
                if(!localRecord){
                    videoplayer.startSaveFile("")
                    text = qsTr("stop video")

                }else {
                    videoplayer.stopSaveFile()
                    text = qsTr("video")

                }
                localRecord = !localRecord;
            }
        }

    }

    FileDialog {
        id: fileDialog
        title: qsTr("choose video")
        nameFilters:  ["all (*.mp4; *.flv; *.)"];
        onAccepted: {
            var str = JSON.stringify(fileDialog.fileUrl)
            var file_path = JSON.parse(str.replace("file:///",""))
            videoplayer.strVideoPath = file_path
            videoplayer.open()
        }
    }

    Settings{
        id:mySettings
        category:"LoginSetting"
        property string url: addressField.text

    }

    Component.onCompleted: {
        if(vehicle)
        {
            addressField.text = vehicle.playUrl
            mySettings.url = addressField.text
        }
    }

    CusDialog {
        id: urldialog
        title: qsTr("url")
        anchors.centerIn: parent
        width: parent.width/2
        height:parent.height*0.3
        QGCTextField {
            id:  addressField
            anchors.centerIn: parent
            width:parent.width*0.8
            text: mySettings.url
            placeholderText:  qsTr("Enter url")
        }

        onFooterButtonClicked:{
            console.log(label)
            if(label === 1)
            {
                videoplayer.strVideoPath = addressField.text
                videoplayer.open()
            }else if(label === 2) {

            }
            urldialog.close()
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
