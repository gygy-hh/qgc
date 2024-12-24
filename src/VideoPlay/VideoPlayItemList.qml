import QtQuick 2.4
import QtQuick.Controls 2.12
import QtQuick.Layouts 1.3

import QGroundControl.Controls 1.0

Rectangle {
    anchors.left: parent.left
    anchors.bottom: parent.bottom
    height: parent.height/3
    width: parent.width*2/3
    z: QGroundControl.zOrderWidgets

    Rectangle {
        id:address
        width: parent.width/4
        height: parent.height
        color: "lightblue"
        Column {
            anchors.fill: parent
            QGCLabel{
                text:"video urls lists"
                anchors.horizontalCenter: parent.horizontalCenter
            }

            ListView {
                id: listView
                anchors.fill: parent

                model: ListModel {
                    ListElement {
                        name: "1"
                        address: "rtsp://admin:admin@192.168.1.165:8554/live"
                    }
                    ListElement {
                        name: "2"
                        address: "456 Oak Ave."
                    }
                    ListElement {
                        name: "3"
                        address: "789 Elm St."
                    }
                }

                delegate: Item {
                    id: delegateItem
                    height: 40
                    width: listView.width

                    property bool editing: false

                    Rectangle {
                        id: background
                        color: "white"
                        border.color: "black"
                        border.width: 1
                        anchors.fill: parent

                        Text {
                            id: idText
                            text: model.name
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !delegateItem.editing
                        }

                        TextField  {
                            id: idField
                            width:40
                            text: model.name
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter

                            visible: delegateItem.editing

                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    idField.forceActiveFocus()
                                }
                            }
                        }

                        Text {
                            id: addressText
                            text: model.address
                            anchors.left: idText.right
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !delegateItem.editing

                            Drag.active: dragArea.drag.active;//拖放激活
                            Drag.supportedActions: Qt.CopyAction;//拖放动作-复制内容
                            Drag.dragType: Drag.Automatic;//拖放类型
                            Drag.mimeData: {"text": model.address};//拖放数据类型-文本

                            //鼠标区域
                            MouseArea {
                                id: dragArea;
                                anchors.fill: parent;
                                drag.target: parent;

                            }
                        }

                        TextField  {
                            id: addressField
                            text: model.address
                            anchors.left: idField.right
                            anchors.verticalCenter: parent.verticalCenter
                            visible: delegateItem.editing

                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    console.log("address")
                                    addressField.forceActiveFocus()

                                }
                            }
                        }

                        QGCButton {
                            id: editButton
                            width:40

                            text: "Edit"
                            anchors.right: deleteButton.left
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !delegateItem.editing
                            onClicked: {
                                delegateItem.editing = true
                                listView.currentIndex = index
                            }
                        }

                        QGCButton {
                            id: deleteButton
                            width:40

                            text: "Dele"
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !delegateItem.editing
                            onClicked: {
                                listView.model.remove(index)
                            }
                        }

                        QGCButton {
                            id: saveButton
                            width:40
                            text: "Save"
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            visible: delegateItem.editing
                            onClicked: {
                                model.name = idField.text
                                model.address = addressField.text
                                delegateItem.editing = false
                            }
                        }

                        QGCButton {
                            id: cancelButton
                            width:40
                            text: "Cancel"
                            anchors.right: saveButton.left
                            anchors.verticalCenter: parent.verticalCenter
                            visible: delegateItem.editing
                            onClicked: {
                                idField.text = model.name
                                addressField.text = model.address
                                delegateItem.editing = false
                            }
                        }
                    }
                }
            }

            QGCButton {
                id: addButton
                text: "Add"
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                onClicked: {
                    listView.model.append({"name": "", "address": ""})
                    listView.currentIndex = listView.model.count - 1
                    listView.currentItem.editing = true
                }
            }
        }
    }

    RowLayout {
        anchors.left: address.right
        anchors.right: parent.right
        anchors.top:parent.top
        anchors.bottom:parent.bottom
        // spacing: 2
        Repeater  {
            model:2
            Rectangle {
                Layout.fillHeight: true
                Layout.fillWidth: true
                border.color: "lightblue"
                border.width: 2
                color: "black"
                Text {
                    id:onvideo
                    text:"No video "
                    anchors.centerIn: parent
                    color: "white"
                    font.pixelSize: 26
                    visible: !videoplayer.strVideoPath
                }
                DisplayVideo {
                    id:videoplayer
                    anchors.fill: parent
                    //拖放区域
                    DropArea {
                        id: dropContainer
                        anchors.fill: parent;
                        //接受拖放处理
                        onDropped: {
                            if (drop.supportedActions == Qt.CopyAction){
                                videoplayer.strVideoPath = drop.getDataAsString("text") //赋值拖放文本给新文本对象
                            }
                            videoplayer.open()
                        }
                    }

//                    MouseArea {
//                        anchors.fill: parent
//                        onClicked: {
//                            videoplayer.sendScreenPoint(mouseX,mouseY)
//                        }
//                    }
                }
            }
        }
    }
}
