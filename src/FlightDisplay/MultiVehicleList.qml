/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15
import QtQuick.Dialogs 1.3
import QtPositioning 5.15

import QGroundControl               1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Controls      1.0
import QGroundControl.Palette       1.0
import QGroundControl.Vehicle       1.0
import QGroundControl.FlightMap     1.0

Item {
    id: root
    property real   _margin:            ScreenTools.defaultFontPixelWidth / 2
    property real   _idItemHeight:      ScreenTools.defaultFontPixelHeight * 3
    property real   _widgetHeight:      ScreenTools.defaultFontPixelHeight * 4
    property color  _textColor:         "white" //"black"
    property real   _rectOpacity:       0.8
    property var    _guidedController:  globals.guidedControllerFlyView

    property real _valueHeight: ScreenTools.defaultFontPixelHeight * 1.3

    property color _bgColor: Qt.rgba(0, 0, 0, 0.8)//"#cc262626"
    property color _labelBorderColor:  "#80000000"  // 半透明黑色描边

    // MAV_TYPE_QUADROTOR=2
    // MAV_TYPE_VTOL_FIXEDROTOR=22,

    QGCPalette { id: qgcPal }

    // 控制所有设备命名（解锁/上锁、开始任务、暂停任务）
    Rectangle {
        id:             mvCommands
        anchors.left:   parent.left
        anchors.right:  parent.right
        height:         mvCommandsColumn.height + (_margin *2)
        color:          _bgColor //Qt.rgba(0, 0, 0, 0.7)
        //   color:          qgcPal.missionItemEditor
        //  opacity:        _rectOpacity
        radius:         _margin
        visible:        false

        DeadMouseArea {
            anchors.fill: parent
        }

        Column {
            id:                 mvCommandsColumn
            anchors.margins:    _margin
            anchors.top:        parent.top
            anchors.left:       parent.left
            anchors.right:      parent.right
            spacing:            _margin

            QGCLabel {
                anchors.left:   parent.left
                anchors.right:  parent.right
                text:           qsTr("The following commands will be applied to all vehicles")
                color:          _textColor
                wrapMode:       Text.WordWrap
                font.pointSize: ScreenTools.smallFontPointSize
                visible:        false
            }

            Row {
                spacing:            _margin

                // 解锁/上锁所有设备
                QGCButton {
                    id:         armButtom
                    text:       QGroundControl.multiVehicleManager.vehicles.count > 0 ? (QGroundControl.multiVehicleManager.vehicles.get(0).armed ? "上锁所有设备" : "解锁所有设备") : ""
                    onClicked:  {
                        armDialog.open()
                    }

                    MessageDialog {
                        id:                 armDialog
                        title:              armButtom.text
                        text:               "确定" + armButtom.text + "吗?"
                        standardButtons:    StandardButton.Yes | StandardButton.No
                        onYes: {
                            let rgVehicle = QGroundControl.multiVehicleManager.vehicles
                            for (var i = 0; i < rgVehicle.count; i++) {
                                rgVehicle.get(i).armed = !rgVehicle.get(i).armed
                            }
                        }
                    }
                }

                QGCButton {
                    text:       qsTr("暂停任务")
                    onClicked:  _guidedController.confirmAction(_guidedController.actionMVPause)
                }

                QGCButton {
                    text:       qsTr("开始任务")
                    onClicked:  _guidedController.confirmAction(_guidedController.actionMVStartMission)
                }
            }
        }
    }

    QGCListView {
        id:                 missionItemEditorListView
        anchors.left:       parent.left
        anchors.right:      parent.right
        //anchors.topMargin:  _margin
        anchors.top:        mvCommands.visible ? mvCommands.bottom : parent.top
        anchors.bottom:     parent.bottom
        spacing:            _margin * 0.8
        orientation:        ListView.Vertical
        model:              QGroundControl.multiVehicleManager.vehicles
        cacheBuffer:        _cacheBuffer < 0 ? 0 : _cacheBuffer
        clip:               true

        property real _cacheBuffer:     height * 2

        delegate: Rectangle {
            height: _column.height + _margin * 2
            width:  parent.width
            color:   _getBgColor(_vehicle.vehicleTypeValue) //"#3C4650"
            function _getBgColor(vehicleTypeValue) {
                if(vehicleTypeValue == 2) return "#1a5fb4"
                if(vehicleTypeValue == 22) return "#26a269"
                return "#1a5fb4"
            }

            radius: _margin

            // index 0 = QGroundControl.multiVehicleManager.vehicles.get(0)
            property var    _vehicle:   object

            property var    _battery_percent: 0
            // 定时更新电池电压
            Timer {
                interval: 500; running: true; repeat: true
                onTriggered: {
                    if(_vehicle) {
                        //console.log("电池电压", _vehicle.batteries.get(0).voltage.valueString)
                        //console.log("电池电量", _vehicle.batteries.get(0).percentRemaining.valueString)
                        _battery_percent = _vehicle.batteries.get(0).percentRemaining.valueString
                    }
                }
            }

            // 渐变背景
//            gradient: Gradient {
//                orientation: Gradient.Horizontal
//                GradientStop { position: 0.0; color: "#1a5fb4" }  // 更深的起始蓝
//               // GradientStop { position: 0.6; color: "#1E90FF" }  // 更深的起始蓝
//                GradientStop { position: 1.0; color: "#0F69AF" }  // 降低饱和度
//             /*
//                // 绿色
//                GradientStop { position: 0.0; color: "#0d8050" }
//                GradientStop { position: 1.0; color: "#26a269" }

//                // 橙色
//                GradientStop { position: 0.0; color: "#f46b45" }
//                GradientStop { position: 1.0; color: "#eea849" }
//                */
//            }

            Column {
                id:                 _column
                width:              parent.width - _margin * 4
                spacing:            _margin * 1.5
                anchors.centerIn:   parent

                // 无人机ID和电池状态
                Row {
                    width: parent.width
                    height: _perHeight
                    spacing: _margin * 2

                    Row {
                        id:                     _idRow
                        height:                 _idItemHeight
                        //spacing:                _margin
                        anchors.verticalCenter: parent.verticalCenter

                        Item {
                            width:                  height
                            height:                 parent.height * 0.8
                            anchors.verticalCenter: parent.verticalCenter
                            QGCColoredImage {
                                color:              "white"
                                //source:             "/InstrumentValueIcons/credit-card.svg"
                                source:             getCustomIcon(_vehicle.vehicleTypeValue, _vehicle.vtolInFwdFlight)
                                height:             parent.height * 0.6
                                width:              height
                                anchors.centerIn:   parent
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    mainWindow.locateVehicle(_vehicle.coordinate)
                                }
                            }
                        }

                        // 设备ID
                        Rectangle {
                            width:                          _vehicleIdLabel.width + _margin * 5
                            height:                         _vehicleIdLabel.height + _margin * 1.5
                            color:                          "#ff8800"
                            radius:                         _margin
                            anchors.verticalCenter:         parent.verticalCenter

                            QGCLabel {
                                id:                         _vehicleIdLabel
                                text:                       _vehicle.id // "ID: " + _vehicle.id
                                anchors.centerIn:           parent
                                color:                      "white"
                                font.bold:                  true
                                font.family:                ScreenTools.demiboldFontFamily
                            }
                        }
                    }

                    /*
                    QGCLabel {
                        id:                 _vehicleIdLabel
                        width:              ScreenTools.defaultFontPixelWidth * 10
                        text:               "ID: " + _vehicle.id
                        font.pointSize:     ScreenTools.defaultFontPointSize * 1.5
                        font.bold:          true
                        color:              _valueColor
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    */

                    // 设备位置（经纬度） + 设备电池电量
                    Row {
                        height:             ScreenTools.defaultFontPixelHeight * 2
                        width:              parent.width - _idRow.width - parent.spacing
                        spacing:            _margin
                        anchors.verticalCenter: parent.verticalCenter

                        Item {
                            id:                 _positionItem
                            height:             parent.height
                            width:              Math.max(_coordinateLabel.width, _positionLabel2.width) //parent.width

                            QGCLabel {
                                id:             _coordinateLabel
                                text:           _getCoordinate(_showGauss)
                                function _getCoordinate(showGauss) {
                                    if(showGauss) {
                                        var result = mainWindow.wgs84ToGauss(_vehicle.coordinate.latitude, _vehicle.coordinate.longitude);
                                        return  "地理坐标 " + "(" + result.x.toFixed(2) + ", "  + result.y.toFixed(2) + ")"
                                    } else {
                                        return  "地理坐标 " + "(" + _vehicle.coordinate.latitude.toFixed(6)
                                           + ", "  + _vehicle.coordinate.longitude.toFixed(6)
                                           + ", "  + _vehicle.altitudeAMSL.rawValue.toFixed(1) + ")" //"(90.1231234, 123.1231234)"
                                    }
                                }

                                color:          "white"
                                anchors.left:   parent.left
                                style:          Text.Outline
                                styleColor:     _labelBorderColor

                                property bool _showGauss: false

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: {
                                        _coordinateLabel._showGauss = !_coordinateLabel._showGauss
                                        //var result = mainWindow.wgs84ToGauss(_vehicle.coordinate.latitude, _vehicle.coordinate.longitude);
                                        //var result = mainWindow.wgs84ToGauss(39.9087, 116.3975);
                                        //console.log("X:", result.x.toFixed(2), "Y:", result.y.toFixed(2), "Zone:", result.zone);
                                    }
                                }

                                /*
                                Connections {
                                    target: QGroundControl
                                    onGaussConverted: {
                                        console.log("X:", x.toFixed(2), "Y:", y.toFixed(2), "Zone:", zone);
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: {
                                        QGroundControl.convert(42.252443, 112.741738);
                                    }
                                }
                                */
                            }

                            QGCLabel {
                                id:             _positionLabel2
                                text:           "机体坐标 " + "(" + _vehicle.localPosition.x.value.toFixed(4)
                                                + ", "  + _vehicle.localPosition.y.value.toFixed(4)
                                                + ", "  + -_vehicle.localPosition.z.value.toFixed(4) + ")"
                                color:          "white"
                                style:          Text.Outline
                                styleColor:     _labelBorderColor
                                anchors.bottom: parent.bottom
                            }
                        }

                        // 电量相关
                        Item {
                            height:             parent.height
                            width:              parent.width - _positionItem.width - parent.spacing

                            QGCLabel {
                                text:           "电量 " + _battery_percent+ "%"
                                color:          "white"
                                anchors.right:  parent.right
                                style:          Text.Outline
                                styleColor:     _labelBorderColor
                            }

                            ProgressBar {
                                value:          _battery_percent / 100
                                width:          parent.width
                                height:         ScreenTools.defaultFontPixelHeight * 0.8
                                anchors.bottom: parent.bottom

                                background: Rectangle {
                                    implicitWidth: 100
                                    implicitHeight: 10
                                    color: "#e0e0e0"
                                    radius: 5
                                }

                                contentItem: Item {
                                    implicitWidth: 100
                                    implicitHeight: 10

                                    Rectangle {
                                        width: parent.width * parent.parent.value
                                        height: parent.height
                                        radius: 5
                                        color: _battery_percent > 70 ? "#2ecc71" : _battery_percent > 30 ? "#f39c12" : "#e74c3c"
                                    }
                                }
                            }
                        }
                    }
                }

                Item {
                    width: parent.width
                    height: infoGrid.height //parent.height - _perHeight - parent.spacing

                    // 网格布局展示颜色方块
                    // 自适应网格布局
                    Flow {
                        id: infoGrid
                        //anchors.fill: parent
                        spacing: _margin * 1.5
                        width: parent.width * 0.75

                        property int itemWidth:  ScreenTools.defaultFontPixelWidth * 10   // 每个方块的基础宽度
/*
                        // 动态创建参数项
                        InfoItem {
                            label: "离家距离"
                            value: _vehicle.distanceToHome.rawValue.toFixed(1) + " m"
                            width: infoGrid.itemWidth
                        }
                        */

                        InfoItem {
                            label: "飞行模式"
                            value: _vehicle ? _vehicle.flightMode : "--.--"
                            width: infoGrid.itemWidth
                        }

                        InfoItem {
                            label: "航时"
                            value: _vehicle ? toHHMMSS(_vehicle.flightTime.value) : "--.--"
                            width: infoGrid.itemWidth

                            function toHHMMSS(totalSeconds) {
                                const hours = Math.floor(totalSeconds / 3600);
                                const minutes = Math.floor((totalSeconds - (hours * 3600)) / 60);
                                const seconds = totalSeconds - (hours * 3600) - (minutes * 60);

                                return [hours, minutes, Math.round(seconds)] // 将秒数四舍五入
                                .map(val => val < 10 ? "0" + val : val)  // 数字小于10时，前面加0
                                .join(':'); // 用冒号连接成字符串
                            }
                        }

                        InfoItem {
                            label: "总航程"
                            value: _vehicle ? (_vehicle.flightDistance.rawValue.toFixed(1) + " m") : "--.--"
                            width: infoGrid.itemWidth
                        }

                        InfoItem {
                            label: "空速"
                            value: _vehicle.airSpeed.rawValue.toFixed(1) + " m/s"
                            width: infoGrid.itemWidth
                        }

                        InfoItem {
                            label: "地速"
                            value: _vehicle.groundSpeed.rawValue.toFixed(1) + " m/s"
                            width: infoGrid.itemWidth
                        }

                        InfoItem {
                            label: "升降速度"
                            value: _vehicle.climbRate.rawValue.toFixed(1) + " m/s"
                            width: infoGrid.itemWidth
                        }

                        InfoItem {
                            label: "油门"
                            value: _vehicle.throttlePct.rawValue.toFixed(1) + " %"
                            width: infoGrid.itemWidth
                        }

                        InfoItem {
                            label: "俯仰角度"
                            value: _vehicle.pitch.rawValue.toFixed(1) + "°"
                            width: infoGrid.itemWidth
                        }

                        InfoItem {
                            label: "航向角度"
                            value: _vehicle.heading.rawValue.toFixed(1) + "°"
                            width: infoGrid.itemWidth
                        }

                        InfoItem {
                            label: "滚转角度"
                            value: _vehicle.roll.rawValue.toFixed(1) + "°"
                            width: infoGrid.itemWidth
                        }
                    }

                    Item {
                        height: parent.height
                        width: parent.width - infoGrid.width
                        anchors.right: parent.right

                        Column {
                            spacing: 2
                            anchors.centerIn: parent
                            height: parent.height

                            QGCCompassWidget {
                                size:       (parent.height - parent.spacing) / 2
                                usedByMultipleVehicleList: true
                                vehicle:    _vehicle
                                anchors.horizontalCenter: parent.horizontalCenter
                                //anchors.centerIn: parent
                            }

                            QGCAttitudeWidget {
                                size:      (parent.height - parent.spacing) / 2
                                vehicle:    _vehicle
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                        }
                    }
                }

                Item {
                    height: 1
                    width: 1
                }
            }
        }
    } // QGCListView

    property real _perHeight: ScreenTools.defaultFontPixelHeight * 2.5
    property color _nameColor: "#f0f0f0"
    property color _valueColor: "#ffffff"
    component InfoItem: Column {
        property string label
        property string value

        spacing: _margin * 0.33
        width: ScreenTools.defaultFontPixelWidth * 8

        QGCLabel {
            text:           label
            font.pointSize: ScreenTools.defaultFontPointSize * 0.9
            color:          _nameColor
            font.bold:      true
            //style:          Text.Outline
            //styleColor:     _labelBorderColor
        }

        QGCLabel {
            text:           value
            font.pointSize: ScreenTools.defaultFontPointSize
            font.bold:      true
            color:          _valueColor
            style:          Text.Outline
            styleColor:     _labelBorderColor
        }
    }
} // Item
