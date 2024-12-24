import QtQuick 2.3
import QtQuick.Controls 2.4
import QtQuick.Layouts 1.1
import QtQuick.Dialogs 1.0
import Qt.labs.settings 1.0
import QtQuick.Controls.Material 2.12
import QGroundControl                           1.0
import QGroundControl.ScreenTools               1.0
import QGroundControl.Controls                  1.0

Rectangle {
    id: control

    property bool isDecoding: false // true: 解码成功  false: 未成功解码

    property real _buttonSize: ScreenTools.defaultFontPixelHeight * 2

    property int cellRows: 1
    property int cellColumns: 1

    property int cellX: 0
    property int cellY: 0

    property var root

    property int index: -1

    property var vehicle

    x: root ? root.fullscreen ? root.index === index ? root.x : 0 : root.x + cellX * root.cellWidth : 0
    y: root ? root.fullscreen ? root.index === index ? root.y : 0 : root.y + cellY * root.cellHeight : 0
    z: root ? root.fullscreen ? root.index === index ? 0 : -1 : 0 : 0

    width:   root ? root.fullscreen ? root.index === index ? root.width : 0 : root.cellWidth * cellColumns : 0
    height:  root ? root.fullscreen ? root.index === index ? root.height : 0 : root.cellHeight * cellRows : 0
    opacity: root ? root.fullscreen ? root.index === index ? 1.0 : 0.0 : 1.0 : 1.0
    radius: 6
    border.color: qgcPal.buttonText
    border.width: 1
    color:  Qt.lighter(qgcPal.toolbarBackground)

    property bool isRecord: false
    property bool zoomflag: false
    property bool trceFlag :false
    property bool localRecord: false

    DisplayVideo {
        id:videoplayer
        anchors.fill: parent
        onWaitProgress: {
            console.log("onWaitProgress")
            isDecoding = false
            waitLoader.sourceComponent = loadIndicator
        }
        onSendPlayStart: {
            console.log("onSendPlayStart")
            isDecoding = true
            waitLoader.sourceComponent = undefined
        }
        onSendPlayError: {
            console.log("onSendPlayError")
            isDecoding = false
            waitLoader.sourceComponent = undefined
        }

        DropArea {
            id: dropContainer
            anchors.fill: parent;
            onDropped: {
                if (drop.supportedActions == Qt.CopyAction){
                    videoplayer.strVideoPath = drop.getDataAsString("text")
                    console.log("拖动更新Video Url:", videoplayer.strVideoPath)
                }

                videoplayer.open()

                if (root) {
                    root.index = index;
                }
            }
        }
    }

    Loader {
        id:waitLoader
        anchors.centerIn: parent
    }

    // 显示飞机ID
    QGCLabel {
        id:vechicleId
        x:10
        y:20
        text:qsTr("Vechicle:%1").arg(vehicle?vehicle.id:"-.-")
        font.bold: true
        visible: vehicle ? true : false
    }

    // 显示图像id
    QGCLabel {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 10
        text: index + 1
        font.bold: true
        color: "#FF8800"
    }

    // 点击显示全屏画面
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: {
            if (root) {
                //console.log("单击 index", index)
                root.index = index;
            }

            if(mouse.button == Qt.LeftButton) {
                // 左键点击事件
            }

            if(mouse.button == Qt.RightButton) {
                // 右键键点击事件
                menu.open()
                menu.x = mouse.x
                menu.y = mouse.y
            }
        }

        onDoubleClicked: {
            // 双击事件
            if (root) {
                //console.log("[全屏播放] SplitELement:index:", control, index)
                root.fullscreen = !root.fullscreen
            }
        }
    }

    //- 拍照 录像 按钮
    ColumnLayout {
        anchors.right:          parent.right
        anchors.rightMargin:    5
        anchors.verticalCenter: parent.verticalCenter
        spacing: 5

        //-- 拍照
        Item {
            height: _buttonSize
            width: height

            QGCColoredImage {
                height:             parent.height * 0.8
                width:              height
                source:             "qrc:/InstrumentValueIcons/camera.svg"
                fillMode:           Image.PreserveAspectFit
                sourceSize.height:  height
                color:              Qt.rgba(255, 255, 255, 0.5)
                anchors.centerIn:   parent
                MouseArea {
                    anchors.fill:   parent
                    onClicked:   {
                        videoplayer.snapshot()
                    }
                }
            }
        }

        Item {
            height: _buttonSize
            width: height

            QGCColoredImage {
                id:                 videoRecord
                height:             parent.height * 0.8
                width:              height
                source:             "/InstrumentValueIcons/video-camera.svg"
                fillMode:           Image.PreserveAspectFit
                sourceSize.height:  height
                color:              localRecord ? "#99ff0000" : Qt.rgba(255, 255, 255, 0.5)
                anchors.centerIn:   parent

                MouseArea {
                    anchors.fill:   parent
                    onClicked:   {
                        if(!localRecord){
                            videoplayer.startSaveFile("")
                        }else {
                            videoplayer.stopSaveFile()
                        }
                        localRecord = !localRecord;
                    }
                }
            }
        }
    }

    // 右键菜单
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
            onTriggered: {
                videoplayer.snapshot()
            }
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
}
