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
        visible:        true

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
                    text:       QGroundControl.multiVehicleManager.vehicles.count > 0 ? (QGroundControl.multiVehicleManager.vehicles.get(0).armed ? "一键上锁" : "一键解锁") : ""
                    onClicked:  {
                        armDialog.open()
                    }
                    MessageDialog {
                        id:                 armDialog
                        title:              "提示"
                        text:               "确定" + armButtom.text + "无人机吗?"
                        standardButtons:    StandardButton.Yes | StandardButton.No
                        onYes: {
                            let rgVehicle = QGroundControl.multiVehicleManager.vehicles
                            for (var i = 0; i < rgVehicle.count; i++) {
                                if(rgVehicle.get(i).selected) {
                                    console.log(rgVehicle.get(i).id,"号设备发送", armButtom.text, "命令")
                                    //rgVehicle.get(i).armed = !rgVehicle.get(i).armed
                                    rgVehicle.get(i).customArmed(!rgVehicle.get(i).armed)
                                }
                            }
                        }
                    }
                }

                QGCButton {
                    text:       qsTr("一键起飞")
                    onClicked: {
                        _takeoff_Dialog.open()
                    }
                    MessageDialog {
                        id:                 _takeoff_Dialog
                        visible:            false
                        icon:               StandardIcon.Warning
                        standardButtons:    StandardButton.Yes | StandardButton.No
                        title:              ("提示")
                        text:               ("一键控制无人机起飞，确定吗？")
                        onYes: {
                            // 切换至Follow模式
                            var _height = QGroundControl.settingsManager.appSettings.defaultMissionItemAltitude.value
                            console.log("一键起飞高度（设置界面defaultMissionItemAltitude.value） =", _height, "m")
                            var rgVehicle = QGroundControl.multiVehicleManager.vehicles
                            for (var i = 0; i < rgVehicle.count; i++) {
                                if(rgVehicle.get(i).selected) {
                                    console.log(rgVehicle.get(i).id,"号设备发送起飞命令")
                                    rgVehicle.get(i).customTakeoff(_height)
                                }
                            }
                        }
                    }
                }

                QGCButton {
                    id:         _mode_button
                    text:       qsTr("模式切换")
                    Menu {
                        id: flightModesMenu
                    }
                    Component {
                        id: flightModeMenuItemComponent
                        MenuItem {
                            enabled: true
                            onTriggered: {
                                var rgVehicle = QGroundControl.multiVehicleManager.vehicles
                                for (var i = 0; i < rgVehicle.count; i++) {
                                    if(rgVehicle.get(i).selected) {
                                        console.log(rgVehicle.get(i).id,"号设备切换模式", text)
                                        rgVehicle.get(i).flightMode = text
                                        // globals.activeVehicle.flightMode = text
                                    }
                                }

                            }
                        }
                    }
                    property var flightModesMenuItems: []
                    function updateFlightModesMenu() {
                        if (globals.activeVehicle && globals.activeVehicle.flightModeSetAvailable) {
                            var i;
                            // Remove old menu items
                            for (i = 0; i < flightModesMenuItems.length; i++) {
                                flightModesMenu.removeItem(flightModesMenuItems[i])
                            }
                            flightModesMenuItems.length = 0
                            // Add new items
                            for (i = 0; i < globals.activeVehicle.flightModes.length; i++) {
                                var menuItem = flightModeMenuItemComponent.createObject(null, { "text": globals.activeVehicle.flightModes[i] })
                                flightModesMenuItems.push(menuItem)
                                flightModesMenu.insertItem(i, menuItem)
                            }
                        }
                    }
                    Component.onCompleted: _mode_button.updateFlightModesMenu()
                    Connections {
                        target:                 QGroundControl.multiVehicleManager
                        function onActiveVehicleChanged(activeVehicle) { _mode_button.updateFlightModesMenu() }
                    }
                    MouseArea {
                        id:                 mouseArea
                        visible:            true
                        anchors.leftMargin: 5
                        anchors.fill:       parent
                        onClicked:          flightModesMenu.popup((_mode_button.width - flightModesMenu.width) / 2, _mode_button.height)
                    }
                }
            }

            Row {
                spacing:            _margin

                QGCButton {
                    text:       qsTr("开始任务")
                    onClicked: {
                       // _guidedController.confirmAction(_guidedController.actionMVStartMission)

                        /*
                        var rgVehicle = QGroundControl.multiVehicleManager.vehicles
                        for (var i = 0; i < rgVehicle.count; i++) {
                            //rgVehicle.get(i).customStartMission()
                            if(rgVehicle.get(i).selected) {
                                console.log("[开始任务] VehicleId:", rgVehicle.get(i).id)
                                rgVehicle.get(i).startMission()
                            }
                        }
                        */
                        _set_auto_Dialog.open()
                    }
                    MessageDialog {
                        id:                 _set_auto_Dialog
                        visible:            false
                        icon:               StandardIcon.Warning
                        standardButtons:    StandardButton.Yes | StandardButton.No
                        title:              "提示"
                        text:               "一键控制无人机开始任务，确定吗？"
                        onYes: {
                            var rgVehicle = QGroundControl.multiVehicleManager.vehicles
                            for (var i = 0; i < rgVehicle.count; i++) {
                                if(rgVehicle.get(i).selected) {
                                    console.log(rgVehicle.get(i).id,"号设备发送任务命令")
                                    rgVehicle.get(i).customSetFlightMode("Mission") // PX4固件 任务模式 为 Mission
                                }
                            }
                        }
                    }
                }

                QGCButton {
                    text:       qsTr("暂停任务")
                    onClicked: {
                        /*
                        //_guidedController.confirmAction(_guidedController.actionMVPause)
                        let rgVehicle = QGroundControl.multiVehicleManager.vehicles
                        for (var i = 0; i < rgVehicle.count; i++) {
                            if(rgVehicle.get(i).selected) {
                                console.log("[暂停任务] VehicleId:", rgVehicle.get(i).id)
                                rgVehicle.get(i).pauseVehicle()
                            }
                        }
                        */
                        var rgVehicle = QGroundControl.multiVehicleManager.vehicles
                        for (var i = 0; i < rgVehicle.count; i++) {
                            if(rgVehicle.get(i).selected) {
                                console.log(rgVehicle.get(i).id,"号设备发送暂停命令")
                                rgVehicle.get(i).customSetFlightMode("Hold") // PX4固件
                            }
                        }
                    }
                }

                QGCButton {
                    text:       "一键返航"
                   // width:      (parent.width - parent.spacing*2 ) /3
                    onClicked:  {
                        /*
                        let rgVehicle = QGroundControl.multiVehicleManager.vehicles
                        for (var i = 0; i < rgVehicle.count; i++) {
                            if(rgVehicle.get(i).selected) {
                                console.log("[全部返航] VehicleId:", rgVehicle.get(i).id)
                                rgVehicle.get(i).guidedModeRTL(false)
                            }
                        }
                        */
                        _rtl_Dialog.open()
                    }
                    MessageDialog {
                        id:                 _rtl_Dialog
                        visible:            false
                        icon:               StandardIcon.Warning
                        standardButtons:    StandardButton.Yes | StandardButton.No
                        title:              ("提示")
                        text:               ("一键控制无人机返航，确定吗？")
                        onYes: {
                            var rgVehicle = QGroundControl.multiVehicleManager.vehicles
                            for (var i = 0; i < rgVehicle.count; i++) {
                                if(rgVehicle.get(i).selected) {
                                    console.log(rgVehicle.get(i).id,"号设备发送返航命令")
                                    rgVehicle.get(i).customSetFlightMode("Return") // PX4固件 返航 为 Return
                                }
                            }
                        }
                    }
                }
            }
        }

        CheckBox {
            id: topRightCheckBox
            text: "<font color='white'>全选</font>"
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: _margin / 2
            checked: true
            onCheckedChanged: {
                for (var i = 0; i < QGroundControl.multiVehicleManager.vehicles.count; i++) {
                    var _vehicle = QGroundControl.multiVehicleManager.vehicles.get(i)
                    _vehicle.selected = checked
                }
            }
        }
    }

    QGCListView {
        id:                 missionItemEditorListView
        anchors.left:       parent.left
        anchors.right:      parent.right
        anchors.topMargin:  mvCommands.visible ? _margin : 0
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
            opacity: _vehicle.selected ? 1 : 0.7

            function _getBgColor(vehicleTypeValue) {
                if(vehicleTypeValue == 1) return "#26a269"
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

            // ########### 左侧数据面板 ###########
            Item {
                width: parent.width - _rightItem.width
                height: parent.height

                Column {
                    id:                 _column
                    width:              parent.width - _margin * 2
                    spacing:            _margin * 1.5
                    anchors.centerIn:   parent

                    // 无人机ID
                    Row {
                        width: parent.width
                        height: _perHeight
                        spacing: 2 //_margin * 2

                        // ############# 图标+iD #############
                        Column {
                            id:                     _idRow
                            height:                 parent.height * 0.9
                            spacing:                2
                            anchors.verticalCenter: parent.verticalCenter

                            Item {
                                width:                  height
                                height:                 parent.height - _deviceIdItem.height - parent.spacing
                                anchors.horizontalCenter:       parent.horizontalCenter
                               // anchors.verticalCenter: parent.verticalCenter
                                QGCColoredImage {
                                    color:              "white"
                                    //source:             "/InstrumentValueIcons/credit-card.svg"
                                    source:             getCustomIcon(_vehicle.vehicleTypeValue, _vehicle.vtolInFwdFlight)
                                    height:             parent.height * 0.9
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
                                id:                             _deviceIdItem
                                width:                          _vehicleIdLabel.width + _margin * 5
                                height:                         _vehicleIdLabel.height + _margin * 1.2
                                color:                          "#ff8800"
                                radius:                         _margin
                                anchors.horizontalCenter:       parent.horizontalCenter
                               // anchors.verticalCenter:         parent.verticalCenter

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

                        Item {
                            width: _margin * 2;     height: 1
                        }

                        // ############# 自定义电池模块 #############
                        Item {
                            height: parent.height * 0.8
                            width: height * 0.55
                            anchors.verticalCenter:         parent.verticalCenter

                            Column {
                                id: batteryContainer
                                spacing: 2
                                anchors.centerIn: parent
                                width: parent.width
                                height: parent.height

                                // 电池外框
                                Rectangle {
                                    id: batteryOutline
                                    width: parent.width
                                    height: parent.height
                                    color: "transparent"
                                    border.color: "white"
                                    border.width: 2
                                    radius: 3

                                    // 电池正极头
                                    Rectangle {
                                        width: parent.width * 0.33
                                        height: 4
                                        color: "white"
                                        anchors.top: parent.top
                                        anchors.topMargin: -4
                                        anchors.horizontalCenter: parent.horizontalCenter
                                    }

                                    // 电池电量填充容器（从下往上填充）
                                    Column {
                                        anchors {
                                            fill: parent
                                            margins: 3
                                        }
                                        spacing: 2
                                        rotation: 180

                                        // 根据电量显示不同数量的电池格
                                        Repeater {
                                            //model: 5
                                            model: {
                                                if (_battery_percent <= 20) return 1;
                                                if (_battery_percent <= 40) return 2;
                                                if (_battery_percent <= 60) return 3;
                                                if (_battery_percent <= 80) return 4;
                                                return 5;
                                            }
                                            Rectangle {
                                                width: batteryOutline.width - 6
                                                height: (batteryOutline.height - 16) / 5 // 平均分成5格
                                                color: {
                                                    if (_battery_percent <= 20) return "#e74c3c"; // 红色
                                                    if (_battery_percent <= 40) return "#f39c12"; // 橙色
                                                    if (_battery_percent <= 60) return "#f1c40f"; // 黄色
                                                    if (_battery_percent <= 80) return "#2ecc71"; // 浅绿
                                                    return "#27ae60"; // 深绿
                                                }
                                                radius: 1
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Column {
                            spacing: _margin / 2
                            anchors.verticalCenter: parent.verticalCenter
                            QGCLabel {
                                text: "电量"
                                color: "white"
                                font.bold: true
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                            QGCLabel {
                                text: _battery_percent + "%"
                                color: "white"
                                font.bold: true
                                anchors.horizontalCenter: parent.horizontalCenter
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

                        Item {
                            width: _margin * 2;     height: 1
                        }

                        // ############# 设备位置（经纬度） #############
                        Row {
                            height:             ScreenTools.defaultFontPixelHeight * 2.3
                            //width:              parent.width - _idRow.width - parent.spacing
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
                                            return  "高斯坐标 " + "(" + _coordinateLabel.hs_x + ", "  + _coordinateLabel.hs_y + ")"
                                        } else {
                                            return  "地理坐标 " + "(" + _vehicle.coordinate.latitude.toFixed(6)
                                               + ", "  + _vehicle.coordinate.longitude.toFixed(6)
                                               + ", "  + _vehicle.altitudeAMSL.rawValue.toFixed(1) + ")" //"(90.1231234, 123.1231234)"
                                        }
                                    }

                                    color:          "white"
                                    anchors.left:   parent.left
                                    font.bold:      true
                                    font.pointSize: ScreenTools.defaultFontPointSize //* 1.2
                                    //style:          Text.Outline
                                    //styleColor:     _labelBorderColor

                                    property bool _showGauss: false
                                    property var hs_x: 0
                                    property var hs_y: 0
                                    /*
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: {
                                            _coordinateLabel._showGauss = !_coordinateLabel._showGauss
                                            //var result = mainWindow.wgs84ToGauss(_vehicle.coordinate.latitude, _vehicle.coordinate.longitude);
                                            //var result = mainWindow.wgs84ToGauss(39.9087, 116.3975);
                                            //console.log("X:", result.x.toFixed(2), "Y:", result.y.toFixed(2), "Zone:", result.zone);
                                        }
                                    }
                                    */

                                    Connections {
                                        target: QGroundControl
                                        onGaussConverted: {
                                            console.log("高斯坐标 - X:", x.toFixed(2), "Y:", y.toFixed(2), "Zone:", zone);
                                            _coordinateLabel.hs_x = x.toFixed(2)
                                            _coordinateLabel.hs_y = y.toFixed(2)
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: {
                                            _coordinateLabel._showGauss = !_coordinateLabel._showGauss
                                            if(_coordinateLabel._showGauss) {
                                                converTimer.start()
                                            } else {
                                                converTimer.stop()
                                            }
                                        }
                                    }
                                    // 定时更新电池电压
                                    Timer {
                                        id: converTimer
                                        interval: 200; running: false; repeat: true
                                        onTriggered: {
                                            if(_vehicle) {
                                               QGroundControl.convert_coordinate(_vehicle.coordinate.latitude, _vehicle.coordinate.longitude);
                                            }
                                        }
                                    }
                                }

                                QGCLabel {
                                    id:             _positionLabel2
                                    text:           "本地坐标 " + "(" + _vehicle.localPosition.x.value.toFixed(4)
                                                    + ", "  + _vehicle.localPosition.y.value.toFixed(4)
                                                    + ", "  + -_vehicle.localPosition.z.value.toFixed(4) + ")"
                                    color:          "white"
                                    font.bold:      true
                                    font.pointSize: ScreenTools.defaultFontPointSize //* 1.2
                                    //style:          Text.Outline
                                    //styleColor:     _labelBorderColor
                                    anchors.bottom: parent.bottom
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
                            spacing: _margin * 4
                            width: parent.width  //* 0.75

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
                                label: "油门"
                                value: _vehicle.throttlePct.rawValue.toFixed(1) + " %"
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

                            // 占位符
                            InfoItem {
                                label: "  "
                                value: "  "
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

                            /*
                            InfoItem {
                                label: "电量"
                                value: _battery_percent + "%"
                                width: infoGrid.itemWidth
                            }
                            */
                        }
                    }

                    Item {
                        height: 1
                        width: 1
                    }
                }
            }

            // ########### 右侧仪表盘 ###########
            Rectangle {
                id:     _rightItem
                height: parent.height
                width:  height / 2
                anchors.right: parent.right
                color: "transparent"

                Column {
                    anchors.centerIn: parent
                    height: parent.height
                    width: parent.width

                    Item {
                        height: parent.height / 2
                        width: height

                        QGCCompassWidget {
                            usedByMultipleVehicleList: true
                            vehicle:    _vehicle
                            size:       parent.width - _margin / 2
                            anchors.centerIn: parent
                        }
                    }

                    Item {
                        height: parent.height / 2
                        width: height

                        QGCAttitudeWidget {

                            vehicle:    _vehicle
                            size:       parent.width - _margin / 2
                            anchors.centerIn: parent
                        }
                    }
                }
            }

            CheckBox {
                id: itemCheckBox
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: _margin / 2
                checked: _vehicle.selected ? true : false
                onCheckedChanged: {
                    _vehicle.selected = checked

                    /*
                    if(!checked)
                        topRightCheckBox.checked = false
                    */
                }
            }
        }
    } // QGCListView

    property real _perHeight: ScreenTools.defaultFontPixelHeight * 3.5
    property color _nameColor: "#ffffff"
    property color _valueColor: "#ffffff"
    component InfoItem: Column {
        property string label
        property string value

        spacing: _margin * 0.33
        width: ScreenTools.defaultFontPixelWidth * 8

        QGCLabel {
            text:           label
            font.pointSize: ScreenTools.defaultFontPointSize //* 0.9
            color:          _nameColor
            font.bold:      true
            //style:          Text.Outline
            //styleColor:     _labelBorderColor
        }

        QGCLabel {
            text:           value
            font.pointSize: ScreenTools.defaultFontPointSize * 1.2
            font.bold:      true
            color:          _valueColor
            style:          Text.Outline
            styleColor:     _labelBorderColor
        }
    }
} // Item
