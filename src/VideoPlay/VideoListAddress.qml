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

Rectangle {
    id: panel

    color: qgcPal.toolbarBackground
    width: parent.width
    border.width: 1
    border.color:  qgcPal.text

    property bool  unfold: true

    NumberAnimation {
        id:anim
        target: panel
        property:  "x"
        duration: 200
        to:1
    }

     Component.onCompleted: {
         videoListModel.append({address: urlSettings.value("address1", "rtsp://@192.168.0.1:8554/live")})
         videoListModel.append({address: urlSettings.value("address2", "rtsp://@192.168.0.2:8554/live")})
         videoListModel.append({address: urlSettings.value("address3", "rtsp://@192.168.0.3:8554/live")})
         videoListModel.append({address: urlSettings.value("address4", "rtsp://@192.168.0.4:8554/live")})
         videoListModel.append({address: urlSettings.value("address5", "rtsp://@192.168.0.5:8554/live")})
         videoListModel.append({address: urlSettings.value("address6", "rtsp://@192.168.0.6:8554/live")})
     }

     Component.onDestruction: {
         for (var i = 0; i < listView.model.count; i++) {
             urlSettings.setValue("address" + (i + 1), listView.model.get(i).address)
         }
     }

    Settings {
        id: urlSettings
    }

    ListView {
        id:listView
        width: parent.width
        height: 250
        spacing: 3
        model: ListModel {
            id: videoListModel
        }

        highlight: Rectangle
        {
            width: parent.width * 0.7
            height: parent.height
            Layout.alignment: Qt.AlignVCenter
            Layout.leftMargin: 10
            radius: 8
            color: "green"
            focus: true

            Rectangle{
                height: parent.height * 0.60
                width: 5
                color: "yellow"
                anchors{
                    verticalCenter: parent.verticalCenter
                    right: parent.right
                    rightMargin: 10
                }
                radius: 8
            }

        }

        delegate: Rectangle {
            id: delegateItem
            property bool editing: false
            anchors.horizontalCenter: parent.horizontalCenter
            width: listView.width-10
            height: 25
            color: listView.currentIndex === index ? "#4672C4" : "white"
            border.color: "#A2BBE9"
            border.width: 1
            radius: 3
            clip: true
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    listView.currentIndex = index
                }
            }

            Text {
                text: model.address
                anchors.verticalCenter: parent.verticalCenter
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !editing
                Drag.active: dragArea.drag.active;//拖放激活
                Drag.supportedActions: Qt.CopyAction;//拖放动作-复制内容
                Drag.dragType: Drag.Automatic;//拖放类型
                Drag.mimeData: {"text": model.address};//拖放数据类型-文本
                //鼠标区域
                MouseArea {
                    id: dragArea;
                    anchors.fill: parent;
                    drag.target: parent;
                    onClicked: {
                        listView.currentIndex = index
                    }
                }
            }

            QGCButton {
                id: editButton
                width:40
                height:24
                text: qsTr("Edit")
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: !delegateItem.editing && listView.currentIndex === index
                onClicked: {
                    delegateItem.editing = true
                    listView.currentIndex = index
                }
            }

            QGCTextField {
                id:                     addressField
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.rightMargin: 40
                visible: editing
                text:              model.address
                placeholderText:        qsTr("Enter url")
            }

            QGCButton {
                id: saveButton
                width:40
                height:24
                text: "Save"
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: delegateItem.editing && listView.currentIndex === index
                onClicked: {
                    model.address = addressField.text
                    delegateItem.editing = false
                }
            }
        }
    }

/*
    ListView {
        id:listViewVehicle
        anchors.top:parent.top //listView.bottom
        anchors.topMargin: 10
        anchors.left: parent.left
        anchors.right: parent.right
        height: 300
        model:QGroundControl.multiVehicleManager.vehicles
        delegate: Rectangle {
            id: delegateItem1
            property bool editing: false
            anchors.horizontalCenter: parent.horizontalCenter
            width: listViewVehicle.width-10
            height: 25
            color:"transparent" // listViewVehicle.currentIndex === index ? "#4672C4" : "white"
            border.color: "#A2BBE9"
            border.width: 1
            radius: 3
            clip: true
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    listViewVehicle.currentIndex = index
                }
            }

            QGCLabel {
                id:_id
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text:object.id
            }

            QGCLabel {
                id:_url
                anchors.left: _id.right
                anchors.leftMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                text: object.playUrl
                Drag.active: dragArea1.drag.active;//拖放激活
                Drag.supportedActions: Qt.CopyAction;//拖放动作-复制内容
                Drag.dragType: Drag.Automatic;//拖放类型
                Drag.mimeData: {"text": object.id};//拖放数据类型-文本
                //鼠标区域
                MouseArea {
                    id: dragArea1;
                    anchors.fill: parent;
                    drag.target: parent;
                    onClicked: {
                        listViewVehicle.currentIndex = index
                    }
                }
            }
        }
    }
    */

    Rectangle {
        width: 34;
        height: width*1.2;
        radius: width/2;
        color: "#f5f5f5";
        border.color:"gray"
        border.width: 5;
        anchors.left: listView.right;
        anchors.leftMargin: -width/2;
        anchors.verticalCenter: parent.verticalCenter;
        anchors.verticalCenterOffset: 60

        QGCColoredImage {
            width: 24;
            height: 24;
            anchors.centerIn: parent;
            rotation: unfold ? 180 : 0;
            source: "qrc:/res/ArrowRight.svg";
            color: "black"
        }

        Behavior on opacity {
            NumberAnimation { duration: 1000 }
        }
        MouseArea{
            anchors.fill: parent;
            hoverEnabled: true

            onEntered: {
                parent.opacity = 1
            }

            onExited: {
                parent.opacity = 0.2
            }
            onClicked: {
                unfold = !unfold;
                if(anim.to ==1)
                {
                    // 开始动画
                    anim.to = -panel.width;
                    anim.start();

                }else {
                    anim.to = 1;
                    anim.start();
                }
            }
        }
    }
}
