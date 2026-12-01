_addon.name = 'TradePlayer'
_addon.author = 'Tny5989 (Modified by Maxom)'
--Updated to 0.2.1b by Skynet
--Added "party" target to trade to all party members
--Added "all" keyword to trade full count of desired item in inventory
--Added named trade lists (lists/<name>.txt): //tp list <name> <target>
_addon.version = '0.2.2'
_addon.commands = {'tradeplayer', 'tp'}
--Combined into a single file (util/, model/ and command/ folders are no longer needed)
--Removed the sender-inventory-full check; skip characters with nothing to trade quickly in //tp everyone

--------------------------------------------------------------------------------
-- All of the addon's former files (util/, model/, command/) live in this one file.
-- Each is wrapped in a function and loaded on first require, exactly like before.
--------------------------------------------------------------------------------
local _real_require = require
local _modules, _loaded = {}, {}

local function require(name)
    if _loaded[name] ~= nil then return _loaded[name] end
    local define = _modules[name]
    if not define then return _real_require(name) end
    local result = define()
    if result == nil then result = true end
    _loaded[name] = result
    return result
end

--------------------------------------------------------------------------------
-- module: util/data
--------------------------------------------------------------------------------
_modules['util/data'] = function()
    local Data = {}

    --------------------------------------------------------------------------------
    function Data.ReadInt32(bin, start)
        local value = 0
        local bytes = bin

        if bytes == nil then
            return nil
        end

        value = bit.bor(value, string.byte(bytes, start + 0))
        value = bit.bor(value, bit.lshift(string.byte(bytes, start + 1), 8))
        value = bit.bor(value, bit.lshift(string.byte(bytes, start + 2), 16))
        value = bit.bor(value, bit.lshift(string.byte(bytes, start + 3), 24))

        return value
    end

    --------------------------------------------------------------------------------
    function Data.ReadInt16(bin, start)
        local value = 0
        local bytes = bin

        if bytes == nil then
            return nil
        end

        value = bit.bor(value, string.byte(bytes, start + 0))
        value = bit.bor(value, bit.lshift(string.byte(bytes, start + 1), 8))

        return value
    end

    return Data
end

--------------------------------------------------------------------------------
-- module: util/packets
--------------------------------------------------------------------------------
_modules['util/packets'] = function()
    local Packets = require('packets')

    local last_packets = {}
    local tracking = {[0x022] = true}

    --------------------------------------------------------------------------------
    -- Interprets a section of data as a number.
    --
    -- param [in] dat_string - The data to interpret.
    -- param [in] start      - The index of the first bit to interpret.
    -- param [in] stop       - The index of the last bit to interpret.
    --
    -- Returns the interpreted number.
    --
    function Packets.get_bit_packed(dat_string, start, stop)
        -- Copied from Battlemod
        local newval = 0
        local c_count = math.ceil(stop/8)
        while c_count >= math.ceil((start+1)/8) do
            local cur_val = dat_string:byte(c_count)
            local scal = 256
            if c_count == math.ceil(stop/8) then
                cur_val = cur_val%(2^((stop-1)%8+1))
            end
            if c_count == math.ceil((start+1)/8) then
                cur_val = math.floor(cur_val/(2^(start%8)))
                scal = 2^(8-start%8)
            end
            newval = newval*scal + cur_val
            c_count = c_count - 1
        end
        return newval
    end

    --------------------------------------------------------------------------------
    function Packets.is_duplicate(id, pkt)
        if tracking[id] then
            local pid = Packets.get_bit_packed(pkt, 0, 32)
            if last_packets[id] and last_packets[id] == pid then
                return true
            end
            last_packets[id] = pid
        end
        return false
    end

    return Packets
end

--------------------------------------------------------------------------------
-- module: util/settings
--------------------------------------------------------------------------------
_modules['util/settings'] = function()
    local config = require('config')

    local settings = {}
    settings.config = {}

    --------------------------------------------------------------------------------
    -- Generate default values for the addon.
    --
    -- Returns a dicitionary with defaulted values.
    --
    local function defaults()
        local defaults = {}
        defaults.maxdistance = 25.0
        defaults.timeout = 2.0

        return defaults
    end

    --------------------------------------------------------------------------------
    -- Load addon configuration.
    --
    function settings.load()
        settings.config = config.load('data\\settings.xml', defaults())
    end

    --------------------------------------------------------------------------------
    -- Saves addon configuration.
    --
    function settings.save()
        config.save(settings.config)
    end

    return settings
end

--------------------------------------------------------------------------------
-- module: model/inventory/nil
--------------------------------------------------------------------------------
_modules['model/inventory/nil'] = function()
    --------------------------------------------------------------------------------
    --------------------------------------------------------------------------------
    local NilInventory = {}
    NilInventory.__index = NilInventory
    NilInventory.INVALID_INDEX = -1

    --------------------------------------------------------------------------------
    function NilInventory:NilInventory()
        local o = {}
        setmetatable(o, self)
        return o
    end

    --------------------------------------------------------------------------------
    function NilInventory:FreeSlots()
        return 0
    end

    --------------------------------------------------------------------------------
    function NilInventory:ItemCount(id)
        return 0
    end

    --------------------------------------------------------------------------------
    function NilInventory:ItemIndex(id)
        return NilInventory.INVALID_INDEX
    end

    --------------------------------------------------------------------------------
    function NilInventory:Type()
        return 'NilInventory'
    end

    --------------------------------------------------------------------------------
    function NilInventory:Update()
    end

    return NilInventory
end

--------------------------------------------------------------------------------
-- module: model/inventory/player
--------------------------------------------------------------------------------
_modules['model/inventory/player'] = function()
    local NilInventory = require('model/inventory/nil')

    --------------------------------------------------------------------------------
    --------------------------------------------------------------------------------
    local PlayerInventory = NilInventory:NilInventory()
    PlayerInventory.__index = PlayerInventory

    --------------------------------------------------------------------------------
    function PlayerInventory:PlayerInventory(bag)
        local o = NilInventory:NilInventory()
        setmetatable(o, self)
        o._bag = bag
        o._items = {}
        return o
    end

    --------------------------------------------------------------------------------
    function PlayerInventory:FreeSlots()
        return self._items.max - self._items.count
    end

    --------------------------------------------------------------------------------
    function PlayerInventory:ItemCount(id)
        local count = 0
        for _, value in pairs(self._items) do
            if type(value) == 'table' and value.id == id and (id == 65535 or value.status == 0) then
                count = count + value.count
            end
        end
        return count
    end

    --------------------------------------------------------------------------------
    function PlayerInventory:ItemIndex(id, mincount, excluded_slots)
        mincount = mincount and mincount or 1
        excluded_slots = excluded_slots and excluded_slots or {}
        local best_index, best_count
        for key, value in pairs(self._items) do
            if type(value) == 'table' and value.id == id and not excluded_slots[key]
                and (id == 65535 or value.status == 0) and value.count >= mincount
                and (not best_count or value.count > best_count) then
                best_index, best_count = key, value.count
            end
        end
        if best_index then return best_index, best_count end
        return NilInventory.ItemIndex(self, id)
    end

    --------------------------------------------------------------------------------
    function PlayerInventory:Type()
        return 'PlayerInventory'
    end

    --------------------------------------------------------------------------------
    function PlayerInventory:Update()
        local items = windower.ffxi.get_items()
        if items then
            self._items = items[self._bag.command]
            self._items['0'] = { id = 65535, count = items.gil }
        else
            self._items = {}
        end
    end

    return PlayerInventory
end

--------------------------------------------------------------------------------
-- module: model/inventory/factory
--------------------------------------------------------------------------------
_modules['model/inventory/factory'] = function()
    local NilInventory = require('model/inventory/nil')
    local PlayerInventory = require('model/inventory/player')

    --------------------------------------------------------------------------------
    --------------------------------------------------------------------------------
    local InventoryFactory = {}

    --------------------------------------------------------------------------------
    function InventoryFactory.CreateInventory(bag_num)
        if not bag_num then
            return NilInventory:NilInventory()
        end

        local inv = windower.ffxi.get_items()
        local bag = resources.bags[bag_num]
        local inventory
        if inv and inv.gil >= 0 and inv[bag.command] then
            inventory = PlayerInventory:PlayerInventory(bag)
        else
            inventory = NilInventory:NilInventory()
        end

        inventory:Update()
        return inventory
    end

    return InventoryFactory
end

--------------------------------------------------------------------------------
-- module: model/entity/nil
--------------------------------------------------------------------------------
_modules['model/entity/nil'] = function()
    local NilInventory = require('model/inventory/nil')

    --------------------------------------------------------------------------------
    --------------------------------------------------------------------------------
    local NilEntity = {}
    NilEntity.__index = NilEntity
    NilEntity.MAX_DISTANCE = 2^32

    --------------------------------------------------------------------------------
    function NilEntity:NilEntity()
        local o = {}
        setmetatable(o, self)
        o._id = 0
        o._index = 0
        o._zone = 0
        o._distance = NilEntity.MAX_DISTANCE
        o._type = 'NilEntity'
        o._bag = NilInventory:NilInventory()
        return o
    end

    --------------------------------------------------------------------------------
    function NilEntity:Id()
        return self._id
    end

    --------------------------------------------------------------------------------
    function NilEntity:Index()
        return self._index
    end

    --------------------------------------------------------------------------------
    function NilEntity:Distance()
        return self._distance
    end

    --------------------------------------------------------------------------------
    function NilEntity:Zone()
        return self._zone
    end

    --------------------------------------------------------------------------------
    function NilEntity:Type()
        return self._type
    end

    --------------------------------------------------------------------------------
    function NilEntity:Bag()
        return self._bag
    end

    return NilEntity
end

--------------------------------------------------------------------------------
-- module: model/entity/mob
--------------------------------------------------------------------------------
_modules['model/entity/mob'] = function()
    local NilEntity = require('model/entity/nil')

    --------------------------------------------------------------------------------
    --------------------------------------------------------------------------------
    local MobEntity = NilEntity:NilEntity()
    MobEntity.__index = MobEntity

    --------------------------------------------------------------------------------
    function MobEntity:MobEntity(mob, zone)
        local o = NilEntity:NilEntity()
        setmetatable(o, self)
        o._id = mob.id
        o._index = mob.index
        o._zone = zone
        o._distance = mob.distance
        o._type = 'MobEntity'
        return o
    end

    return MobEntity
end

--------------------------------------------------------------------------------
-- module: model/entity/player
--------------------------------------------------------------------------------
_modules['model/entity/player'] = function()
    local BagFactory = require('model/inventory/factory')
    local NilEntity = require('model/entity/nil')

    --------------------------------------------------------------------------------
    --------------------------------------------------------------------------------
    local PlayerEntity = NilEntity:NilEntity()
    PlayerEntity.__index = PlayerEntity

    --------------------------------------------------------------------------------
    function PlayerEntity:PlayerEntity(player)
        local o = NilEntity:NilEntity()
        setmetatable(o, self)
        o._id = player.id
        o._index = player.index
        o._distance = 0
        o._type = 'PlayerEntity'
        o._bag = BagFactory.CreateInventory(0)
        return o
    end

    return PlayerEntity
end

--------------------------------------------------------------------------------
-- module: model/entity/factory
--------------------------------------------------------------------------------
_modules['model/entity/factory'] = function()
    local MobEntity = require('model/entity/mob')
    local NilEntity = require('model/entity/nil')
    local PlayerEntity = require('model/entity/player')

    --------------------------------------------------------------------------------
    --------------------------------------------------------------------------------
    local EntityFactory = {}

    --------------------------------------------------------------------------------
    function EntityFactory.CreatePlayer()
        local player = windower.ffxi.get_player()
        if not player then
            return NilEntity:NilEntity()
        end

        local mob = windower.ffxi.get_mob_by_id(player.id)
        if not mob then
            return NilEntity:NilEntity()
        end

        return PlayerEntity:PlayerEntity(mob)
    end

    --------------------------------------------------------------------------------
    function EntityFactory.CreateMob(mob_id)
        if not mob_id then
            return NilEntity:NilEntity()
        end

        local mob = windower.ffxi.get_mob_by_id(mob_id)
        if not mob then
            return NilEntity:NilEntity()
        end

        local info = windower.ffxi.get_info()
        if not info or not info.zone then
            return NilEntity:NilEntity()
        end

        return MobEntity:MobEntity(mob, info.zone)
    end

    return EntityFactory
end

--------------------------------------------------------------------------------
-- module: model/interaction/nil
--------------------------------------------------------------------------------
_modules['model/interaction/nil'] = function()
    --------------------------------------------------------------------------------
    --------------------------------------------------------------------------------
    local NilInteraction = {}
    NilInteraction.__index = NilInteraction

    --------------------------------------------------------------------------------
    function NilInteraction:NilInteraction()
        local o = {}
        setmetatable(o, self)
        o._on_success = function() end
        o._on_failure = function() end
        o._type = 'NilInteraction'
        return o
    end

    --------------------------------------------------------------------------------
    function NilInteraction:SetSuccessCallback(f)
        self._on_success = f
    end

    --------------------------------------------------------------------------------
    function NilInteraction:SetFailureCallback(f)
        self._on_failure = f
    end

    --------------------------------------------------------------------------------
    function NilInteraction:OnIncomingData(id, pkt)
        return false
    end

    --------------------------------------------------------------------------------
    function NilInteraction:OnOutgoingData(id, pkt)
        return false
    end

    --------------------------------------------------------------------------------
    function NilInteraction:Type()
        return self._type
    end

    --------------------------------------------------------------------------------
    function NilInteraction:__call()
        self._on_failure()
    end

    return NilInteraction
end

--------------------------------------------------------------------------------
-- module: model/interaction/addtradeitem
--------------------------------------------------------------------------------
_modules['model/interaction/addtradeitem'] = function()
    local NilInteraction = require('model/interaction/nil')

    --------------------------------------------------------------------------------
    local function CreateItemPacket(item, count, slot, index)
        local pkt = packets.new('outgoing', 0x034)
        pkt['Count'] = count
        pkt['Item'] = item
        pkt['Inventory Index'] = index
        pkt['Slot'] = slot
        return pkt
    end

    --------------------------------------------------------------------------------
    --------------------------------------------------------------------------------
    local AddTradeItem = NilInteraction:NilInteraction()
    AddTradeItem.__index = AddTradeItem

    --------------------------------------------------------------------------------
    function AddTradeItem:AddTradeItem(item, count, slot, index)
        local o = NilInteraction:NilInteraction()
        setmetatable(o, self)
        o._item = item
        o._count = count
        o._slot = slot
        o._index = index
        o._to_send = { [1] = function() return {CreateItemPacket(o._item, o._count, o._slot, o._index)} end }
        o._idx = 1
        o._type = 'AddTradeItem'

        setmetatable(o._to_send,
                { __index = function() return function() return {} end end })
        return o
    end

    --------------------------------------------------------------------------------
    function AddTradeItem:_GeneratePackets(data)
        local pkts = self._to_send[self._idx](data)
        self._idx = self._idx + 1
        return pkts
    end

    --------------------------------------------------------------------------------
    function AddTradeItem:__call(data)
        data.player:Bag():Update()
        local pkts = self:_GeneratePackets(data)
        for _, pkt in pairs(pkts) do
            packets.inject(pkt)
        end
        self._on_success()
    end

    return AddTradeItem
end

--------------------------------------------------------------------------------
-- module: model/interaction/finishtrade
--------------------------------------------------------------------------------
_modules['model/interaction/finishtrade'] = function()
    local NilInteraction = require('model/interaction/nil')
    local Data = require('util/data')

    --------------------------------------------------------------------------------
    local function CreateFinishPacket(_)
        local pkt = packets.new('outgoing', 0x033)
        pkt['Type'] = 2
        return pkt
    end

    --------------------------------------------------------------------------------
    --------------------------------------------------------------------------------
    local FinishTrade = NilInteraction:NilInteraction()
    FinishTrade.__index = FinishTrade

    --------------------------------------------------------------------------------
    function FinishTrade:FinishTrade(pid)
        local o = NilInteraction:NilInteraction()
        setmetatable(o, self)
        o._to_send = { [1] = function(data) return {CreateFinishPacket(data)} end }
        o._idx = 1
        o._pid = pid
        o._type = 'FinishTrade'

        setmetatable(o._to_send,
                { __index = function() return function() return {} end end })
        return o
    end

    --------------------------------------------------------------------------------
    function FinishTrade:OnIncomingData(id, pkt)
        if id == 0x022 then
            local type = Data.ReadInt32(pkt, 9)
            local player = Data.ReadInt32(pkt, 5)
            if type == 9 then
                if player == self._pid then
                    self._on_success()
                else
                    self._on_failure()
                    return false
                end
            else
                self._on_failure()
            end
            return true
        else
            return false
        end
    end

    --------------------------------------------------------------------------------
    function FinishTrade:_GeneratePackets(data)
        local pkts = self._to_send[self._idx](data)
        self._idx = self._idx + 1
        return pkts
    end

    --------------------------------------------------------------------------------
    function FinishTrade:__call(data)
        local pkts = self:_GeneratePackets(data)
        for _, pkt in pairs(pkts) do
            packets.inject(pkt)
        end
    end

    return FinishTrade
end

--------------------------------------------------------------------------------
-- module: model/interaction/offertrade
--------------------------------------------------------------------------------
_modules['model/interaction/offertrade'] = function()
    local NilInteraction = require('model/interaction/nil')
    local Data = require('util/data')

    --------------------------------------------------------------------------------
    local function CreateOfferPacket(data)
        local pkt = packets.new('outgoing', 0x032)
        pkt['Target'] = data.target:Id()
        pkt['Target Index'] = data.target:Index()
        return pkt
    end

    --------------------------------------------------------------------------------
    --------------------------------------------------------------------------------
    local OfferTrade = NilInteraction:NilInteraction()
    OfferTrade.__index = OfferTrade

    --------------------------------------------------------------------------------
    function OfferTrade:OfferTrade(pid)
        local o = NilInteraction:NilInteraction()
        setmetatable(o, self)
        o._to_send = { [1] = function(data) return {CreateOfferPacket(data)} end }
        o._idx = 1
        o._pid = pid
        o._type = 'OfferTrade'

        setmetatable(o._to_send,
                { __index = function() return function() return {} end end })
        return o
    end

    --------------------------------------------------------------------------------
    function OfferTrade:OnIncomingData(id, pkt)
        if id == 0x022 then
            local type = Data.ReadInt32(pkt, 9)
            local player = Data.ReadInt32(pkt, 5)
            if type == 0 then
                if player == self._pid then
                    self._on_success()
                else
                    self._on_failure()
                    return false
                end
            else
                self._on_failure()
            end
            return true
        else
            return false
        end
    end

    --------------------------------------------------------------------------------
    function OfferTrade:_GeneratePackets(data)
        local pkts = self._to_send[self._idx](data)
        self._idx = self._idx + 1
        return pkts
    end

    --------------------------------------------------------------------------------
    function OfferTrade:__call(data)
        local pkts = self:_GeneratePackets(data)
        for _, pkt in pairs(pkts) do
            packets.inject(pkt)
        end
    end

    return OfferTrade
end

--------------------------------------------------------------------------------
-- module: model/dialogue/nil
--------------------------------------------------------------------------------
_modules['model/dialogue/nil'] = function()
    --------------------------------------------------------------------------------
    --------------------------------------------------------------------------------
    local NilDialogue = {}
    NilDialogue.__index = NilDialogue

    --------------------------------------------------------------------------------
    function NilDialogue:NilDialogue()
        local o = {}
        setmetatable(o, self)
        o._on_failure = function() end
        o._on_success = function() end
        o._type = 'NilDialogue'

        return o
    end

    --------------------------------------------------------------------------------
    function NilDialogue:SetSuccessCallback(f)
        self._on_success = f
    end

    --------------------------------------------------------------------------------
    function NilDialogue:SetFailureCallback(f)
        self._on_failure = f
    end

    --------------------------------------------------------------------------------
    function NilDialogue:OnIncomingData(id, pkt)
        return false
    end

    --------------------------------------------------------------------------------
    function NilDialogue:OnOutgoingData(id, pkt)
        return false
    end

    --------------------------------------------------------------------------------
    function NilDialogue:Start()
        self._on_failure()
    end

    --------------------------------------------------------------------------------
    function NilDialogue:Type()
        return self._type
    end

    return NilDialogue
end

--------------------------------------------------------------------------------
-- module: model/dialogue/offer
--------------------------------------------------------------------------------
_modules['model/dialogue/offer'] = function()
    local NilDialogue = require('model/dialogue/nil')
    local AddTradeItem = require('model/interaction/addtradeitem')
    local FinishTrade = require('model/interaction/finishtrade')
    local OfferTrade = require('model/interaction/offertrade')
    local NilInteraction = require('model/interaction/nil')

    --------------------------------------------------------------------------------
    --------------------------------------------------------------------------------
    local OfferDialogue = NilDialogue:NilDialogue()
    OfferDialogue.__index = OfferDialogue

    --------------------------------------------------------------------------------
    function OfferDialogue:OfferDialogue(target, player, items)
        local o = NilDialogue:NilDialogue()
        setmetatable(o, self)
        o._target = target
        o._player = player
        o._type = 'OfferDialogue'
        o._interactions = {}
        o._idx = 1

        o._end = NilInteraction:NilInteraction()
        o._end:SetSuccessCallback(function() o._on_success() end)
        o._end:SetFailureCallback(function() o._on_success() end)

        setmetatable(o._interactions, { __index = function() return o._end end })

        o:_AppendInteraction(NilInteraction:NilInteraction())
        o:_AppendInteraction(OfferTrade:OfferTrade(o._target:Id()))
        for slot, data in pairs(items) do
            o:_AppendInteraction(AddTradeItem:AddTradeItem(data.item.id, data.count, slot, data.index))
        end
        o:_AppendInteraction(FinishTrade:FinishTrade(o._target:Id()))

        return o
    end

    --------------------------------------------------------------------------------
    function OfferDialogue:OnIncomingData(id, pkt)
        return (self._interactions[self._idx]:OnIncomingData(id, pkt))
    end

    --------------------------------------------------------------------------------
    function OfferDialogue:OnOutgoingData(id, pkt)
        return self._interactions[self._idx]:OnOutgoingData(id, pkt)
    end

    --------------------------------------------------------------------------------
    function OfferDialogue:Start()
        log('Offering Trade')
        self:_OnSuccess()
    end

    --------------------------------------------------------------------------------
    function OfferDialogue:_AppendInteraction(interaction)
        interaction:SetSuccessCallback(function() self:_OnSuccess() end)
        interaction:SetFailureCallback(function() self._on_failure() end)
        table.insert(self._interactions, interaction)
    end

    --------------------------------------------------------------------------------
    function OfferDialogue:_OnSuccess()
        self._idx = self._idx + 1
        local next = self._interactions[self._idx]
        local data = { target = self._target, player = self._player }

        next(data)
    end

    return OfferDialogue
end

--------------------------------------------------------------------------------
-- module: model/dialogue/factory
--------------------------------------------------------------------------------
_modules['model/dialogue/factory'] = function()
    local OfferDialogue = require('model/dialogue/offer')
    local NilDialogue = require('model/dialogue/nil')
    local NilInventory = require('model/inventory/nil')

    --------------------------------------------------------------------------------
    --------------------------------------------------------------------------------
    local DialogueFactory = {}

    --------------------------------------------------------------------------------
    function DialogueFactory.CreateOfferDialogue(npc, player, items)
        if not npc or npc:Type() == 'NilEntity' then
            log('Unable to find npc')
            return NilDialogue:NilDialogue()
        end

        if not player or player:Type() == 'NilEntity' then
            log('Unable to find player')
            return NilDialogue:NilDialogue()
        end

        if npc:Distance() > settings.config.maxdistance then
            log('Player too far away')
            return NilDialogue:NilDialogue()
        end

        if not items or items == {} then
            log('No items being traded')
            return NilDialogue:NilDialogue()
        end

        -- (removed) a check that refused to trade when the SENDER's own bag was full.
        -- Giving items away does not need a free slot; a full receiver is rejected by the game.

        local slots = {}
        local size = 0
        for _, data in pairs(items) do
            local c = tonumber(data.count)
            local item = data.item
            if player:Bag():ItemCount(tonumber(item.id)) < c then
                log('Not enough items('..data.item.en..')')
                return NilDialogue:NilDialogue()
            end

            local exclusions = {}
            while c > 0 do
                local index, available = player:Bag():ItemIndex(tonumber(item.id), 1, exclusions)
                if index == NilInventory.INVALID_INDEX then
                    log('Unable to find items to trade')
                    return NilDialogue:NilDialogue()
                end

                local amount = math.min(c, available)
                if item.id == 65535 then
                    slots['0'] = { count = amount, item = item, index = index }
                else
                    slots[size + 1] = { count = amount, item = item, index = index }
                    size = size + 1
                end
                exclusions[index] = true
                c = c - amount
            end
        end

        if size > 8 then
            log('Attempting to trade too many items')
            return NilDialogue:NilDialogue()
        end

        return OfferDialogue:OfferDialogue(npc, player, slots)
    end

    return DialogueFactory
end

--------------------------------------------------------------------------------
-- module: command/nil
--------------------------------------------------------------------------------
_modules['command/nil'] = function()
    --------------------------------------------------------------------------------
    --------------------------------------------------------------------------------
    local NilCommand = {}
    NilCommand.__index = NilCommand

    --------------------------------------------------------------------------------
    function NilCommand:NilCommand()
        local o = {}
        setmetatable(o, self)
        o._on_success = function() end
        o._on_failure = function() end
        o._type = 'NilCommand'
        return o
    end

    --------------------------------------------------------------------------------
    function NilCommand:SetSuccessCallback(f)
        self._on_success = f
    end

    --------------------------------------------------------------------------------
    function NilCommand:SetFailureCallback(f)
        self._on_failure = f
    end

    --------------------------------------------------------------------------------
    function NilCommand:OnIncomingData(id, pkt)
        return false
    end

    --------------------------------------------------------------------------------
    function NilCommand:OnOutgoingData(id, pkt)
        return false
    end

    --------------------------------------------------------------------------------
    function NilCommand:Type()
        return self._type
    end

    --------------------------------------------------------------------------------
    function NilCommand:__call()
        self._on_success()
        self._on_success = function() end
        self._on_failure = function() end
    end

    return NilCommand
end

--------------------------------------------------------------------------------
-- module: command/offer
--------------------------------------------------------------------------------
_modules['command/offer'] = function()
    local NilCommand = require('command/nil')
    local EntityFactory = require('model/entity/factory')
    local DialogueFactory = require('model/dialogue/factory')

    --------------------------------------------------------------------------------
    --------------------------------------------------------------------------------
    local OfferCommand = NilCommand:NilCommand()
    OfferCommand.__index = OfferCommand

    --------------------------------------------------------------------------------
    function OfferCommand:OfferCommand(id, items)
        local o = NilCommand:NilCommand()
        setmetatable(o, self)
        o._id = id
        o._items = items
        o._type = 'OfferCommand'
        o._dialogue = DialogueFactory.CreateOfferDialogue(
                EntityFactory.CreateMob(o._id),
                EntityFactory.CreatePlayer(), o._items)
        o._dialogue:SetSuccessCallback(function() o._on_success() end)
        o._dialogue:SetFailureCallback(function() o._on_failure() end)
        return o
    end

    --------------------------------------------------------------------------------
    function OfferCommand:OnIncomingData(id, pkt)
        return self._dialogue:OnIncomingData(id, pkt)
    end

    --------------------------------------------------------------------------------
    function OfferCommand:OnOutgoingData(id, pkt)
        return self._dialogue:OnOutgoingData(id, pkt)
    end

    --------------------------------------------------------------------------------
    function OfferCommand:__call(state)
        self._dialogue:Start()
    end

    return OfferCommand
end

--------------------------------------------------------------------------------
-- module: command/party
--------------------------------------------------------------------------------
_modules['command/party'] = function()
    local NilCommand = require('command/nil')
    local OfferCommand = require('command/offer')

    --------------------------------------------------------------------------------
    --------------------------------------------------------------------------------
    local PartyCommand = NilCommand:NilCommand()
    PartyCommand.__index = PartyCommand

    --------------------------------------------------------------------------------
    function PartyCommand:PartyCommand(items, is_alliance)
        local o = NilCommand:NilCommand()
        setmetatable(o, self)
        o._items = items
        o._type = 'PartyCommand'
        o._is_alliance = is_alliance or false
        o._party_members = {}
        o._current_index = 1
        o._current_command = nil
        o._wait_start_time = nil
        o._all_trades_complete = false
        return o
    end

    --------------------------------------------------------------------------------
    function PartyCommand:GetPartyMembers()
        local party = windower.ffxi.get_party()
        local members = {}

        if not party then
            return members
        end

        local player = windower.ffxi.get_player()

        -- Windower party table keys:
        --   p0 = you, p1-p5 = the rest of your party
        --   a10-a15 = second alliance party, a20-a25 = third alliance party
        local keys = {}
        for i = 1, 5 do keys[#keys + 1] = 'p' .. i end
        if self._is_alliance then
            for i = 10, 15 do keys[#keys + 1] = 'a' .. i end
            for i = 20, 25 do keys[#keys + 1] = 'a' .. i end
        end

        -- member.mob is only set for members who are in range
        for _, key in ipairs(keys) do
            local member = party[key]
            if member and member.mob and not member.mob.is_npc then
                if player and member.mob.id ~= player.id then
                    table.insert(members, member.mob.name)
                end
            end
        end

        return members
    end

    --------------------------------------------------------------------------------
    function PartyCommand:StartNextTrade()
        if self._current_index > #self._party_members then
            -- All trades completed
            self._wait_start_time = nil
            self._current_command = nil
            self._all_trades_complete = true
            -- Don't call _on_success() here - the last trade's success callback already called it
            return
        end

        local member_name = self._party_members[self._current_index]
        local mob = windower.ffxi.get_mob_by_name(member_name)

        if not mob or mob.is_npc then
            log('Could not find party member: ' .. member_name)
            self._current_index = self._current_index + 1
            self:StartNextTrade()
            return
        end

        -- Create an OfferCommand for this party member
        self._current_command = OfferCommand:OfferCommand(mob.id, self._items)
        local is_last_trade = (self._current_index == #self._party_members)
        self._current_command:SetSuccessCallback(function() 
            -- If this is the last trade, mark as complete before calling callback
            if is_last_trade then
                self._all_trades_complete = true
            end
            -- Call parent callback to log "Accepted" message
            self._on_success()
            -- If this is the last trade, we're done (don't start timer)
            if is_last_trade then
                self._current_command = nil
            else
                -- When trade completes, start timer before next member
                self._wait_start_time = os.clock()
                self._current_command = nil
            end
        end)
        self._current_command:SetFailureCallback(function() self._on_failure() end)

        log('Starting trade with ' .. member_name)
        self._current_command()
    end

    --------------------------------------------------------------------------------
    function PartyCommand:CheckWaitTimer()
        local timeout = settings.config.timeout or 2.0
        if self._wait_start_time and (os.clock() - self._wait_start_time) >= timeout then
            self._wait_start_time = nil
            self._current_index = self._current_index + 1
            self._current_command = nil
            self:StartNextTrade()
        end
    end

    --------------------------------------------------------------------------------
    function PartyCommand:OnIncomingData(id, pkt)
        -- Check if we need to move to next trade (3 second wait elapsed)
        self:CheckWaitTimer()

        if self._current_command then
            return self._current_command:OnIncomingData(id, pkt)
        end
        return false
    end

    --------------------------------------------------------------------------------
    function PartyCommand:OnOutgoingData(id, pkt)
        -- Check if we need to move to next trade (3 second wait elapsed)
        self:CheckWaitTimer()

        if self._current_command then
            return self._current_command:OnOutgoingData(id, pkt)
        end
        return false
    end

    --------------------------------------------------------------------------------
    function PartyCommand:__call()
        self._party_members = self:GetPartyMembers()

        if #self._party_members == 0 then
            local member_type = self._is_alliance and 'alliance' or 'party'
            log('No ' .. member_type .. ' members found')
            self._on_failure()
            return
        end

        local member_type = self._is_alliance and 'alliance' or 'party'
        log('Found ' .. #self._party_members .. ' ' .. member_type .. ' member(s)')
        self:StartNextTrade()
    end

    return PartyCommand
end

--------------------------------------------------------------------------------
-- module: command/sequential
--------------------------------------------------------------------------------
_modules['command/sequential'] = function()
    local NilCommand = require('command/nil')
    local OfferCommand = require('command/offer')

    --------------------------------------------------------------------------------
    --------------------------------------------------------------------------------
    local SequentialTradeCommand = NilCommand:NilCommand()
    SequentialTradeCommand.__index = SequentialTradeCommand

    --------------------------------------------------------------------------------
    local function CalculateMaxTradeable(item_resource, stack_size)
        -- Gil (id 65535) has no slot requirements, can trade up to 999,999,999
        if item_resource and tonumber(item_resource.id) == 65535 then
            return 999999999
        end

        -- Max 8 slots per trade
        -- If stack_size is 1 (non-stackable), max is 8
        -- Otherwise, max is 8 * stack_size
        if not stack_size or stack_size == 1 then
            return 8
        end
        return 8 * stack_size
    end

    --------------------------------------------------------------------------------
    function SequentialTradeCommand:SequentialTradeCommand(target_id, item_resource, total_count)
        local o = NilCommand:NilCommand()
        setmetatable(o, self)
        o._target_id = target_id
        o._item_resource = item_resource
        o._total_count = total_count
        o._type = 'SequentialTradeCommand'
        o._current_command = nil
        o._remaining_count = total_count
        o._stack_size = tonumber(item_resource.stack) and tonumber(item_resource.stack) or 1
        o._max_per_trade = CalculateMaxTradeable(item_resource, o._stack_size)
        o._waiting_for_completion = false
        o._delay_timer = nil
        o._all_trades_complete = false
        return o
    end

    --------------------------------------------------------------------------------
    function SequentialTradeCommand:StartNextTrade()
        -- Check if we're done
        if self._remaining_count <= 0 then
            log('All items traded')
            self._all_trades_complete = true
            self._on_success()
            return
        end

        -- Calculate how many to trade in this batch
        local count_to_trade = math.min(self._remaining_count, self._max_per_trade)

        -- Create items array for this trade
        local items = { { item = self._item_resource, count = count_to_trade } }

        -- Create an OfferCommand for this batch
        self._current_command = OfferCommand:OfferCommand(self._target_id, items)
        self._waiting_for_completion = true

        -- Set callbacks
        self._current_command:SetSuccessCallback(function()
            -- Call parent success callback to log "Accepted" for this trade
            self._on_success()
            self:OnTradeCompleted()
        end)
        self._current_command:SetFailureCallback(function()
            self:OnTradeFailed()
        end)

        log('Trading ' .. count_to_trade .. ' of ' .. self._item_resource.en .. ' (' .. self._remaining_count .. ' remaining)')
        self._current_command()
    end

    --------------------------------------------------------------------------------
    function SequentialTradeCommand:OnTradeCompleted()
        if not self._waiting_for_completion then
            return
        end

        self._waiting_for_completion = false
        self._current_command = nil

        -- Update remaining count
        local count_traded = math.min(self._remaining_count, self._max_per_trade)
        self._remaining_count = self._remaining_count - count_traded

        -- Check if we're done before setting delay timer
        if self._remaining_count <= 0 then
            log('All items traded')
            self._all_trades_complete = true
            -- Call _on_success() one more time so the handler can reset the command
            -- This will log "Accepted" again, but we need it to trigger the reset logic
            self._on_success()
            return
        end

        -- Wait before next trade (using configured timeout)
        local timeout = settings.config.timeout or 2.0
        self._delay_timer = os.clock()
        log('Waiting ' .. timeout .. ' seconds before next trade...')
    end

    --------------------------------------------------------------------------------
    function SequentialTradeCommand:OnTradeFailed()
        if not self._waiting_for_completion then
            return
        end

        self._waiting_for_completion = false
        self._current_command = nil
        log('Trade failed, stopping sequential trades')
        self._on_failure()
    end

    --------------------------------------------------------------------------------
    function SequentialTradeCommand:OnIncomingData(id, pkt)
        -- Check if we need to start the next trade after delay
        if self._delay_timer and not self._waiting_for_completion and self._remaining_count > 0 then
            local timeout = settings.config.timeout or 2.0
            local elapsed = os.clock() - self._delay_timer
            if elapsed >= timeout then
                self._delay_timer = nil
                self:StartNextTrade()
            end
        end

        if self._current_command then
            return self._current_command:OnIncomingData(id, pkt)
        end
        return false
    end

    --------------------------------------------------------------------------------
    function SequentialTradeCommand:OnOutgoingData(id, pkt)
        -- Check if we need to start the next trade after delay
        if self._delay_timer and not self._waiting_for_completion and self._remaining_count > 0 then
            local timeout = settings.config.timeout or 2.0
            local elapsed = os.clock() - self._delay_timer
            if elapsed >= timeout then
                self._delay_timer = nil
                self:StartNextTrade()
            end
        end

        if self._current_command then
            return self._current_command:OnOutgoingData(id, pkt)
        end
        return false
    end

    --------------------------------------------------------------------------------
    function SequentialTradeCommand:__call()
        -- Start the first trade
        self:StartNextTrade()
    end


    return SequentialTradeCommand
end

--------------------------------------------------------------------------------
-- module: command/factory
--------------------------------------------------------------------------------
_modules['command/factory'] = function()
    local NilCommand = require('command/nil')
    local OfferCommand = require('command/offer')
    local PartyCommand = require('command/party')
    local SequentialTradeCommand = require('command/sequential')
    local EntityFactory = require('model/entity/factory')

    --------------------------------------------------------------------------------
    --------------------------------------------------------------------------------
    local CommandFactory = {}

    --------------------------------------------------------------------------------
    local function GetItemResource(name)
        for key, value in pairs(resources.items) do
            if value.en:lower() == name:lower() then
                return value
            end
        end
        return nil
    end

    --------------------------------------------------------------------------------
    local function CalculateMaxTradeable(item_resource, stack_size)
        -- Gil (id 65535) has no slot requirements, can trade up to 999,999,999
        if item_resource and tonumber(item_resource.id) == 65535 then
            return 999999999
        end

        -- Max 8 slots per trade
        -- If stack_size is 1 (non-stackable), max is 8
        -- Otherwise, max is 8 * stack_size
        if not stack_size or stack_size == 1 then
            return 8
        end
        return 8 * stack_size
    end

    --------------------------------------------------------------------------------
    local function ResolveCount(count, item_resource)
        -- Check if count is the 'all' keyword (case-insensitive)
        if tostring(count):lower() == 'all' then
            -- Get the player entity and inventory
            local player = EntityFactory.CreatePlayer()
            if player:Type() == 'NilEntity' then
                return nil, 'Unable to get player inventory'
            end

            -- Update the inventory to get current item counts
            player:Bag():Update()

            -- Get the count of the item in inventory
            local item_count = player:Bag():ItemCount(tonumber(item_resource.id))
            return item_count
        end

        -- If not 'all', return the count as-is (will be validated later)
        return count
    end

    --------------------------------------------------------------------------------
    function CommandFactory.CreateCommand(...)
        local args = {...}
        local player = windower.ffxi.get_player()
        if not player then
            log('Not logged in')
            return NilCommand:NilCommand()
        end

        -- Check if the last argument is "party" or "ally"
        local last_arg = args[#args]
        local last_arg_lower = last_arg and tostring(last_arg):lower()
        local is_party_command = last_arg_lower == 'party'
        local is_ally_command = last_arg_lower == 'ally'

        if is_party_command or is_ally_command then
            -- Remove the command keyword from args
            table.remove(args, #args)

            -- Parse items (count/item pairs)
            local items = {}
            while #args > 0 do
                local count = table.remove(args, 1)
                local item = table.remove(args, 1)
                local converted = windower.convert_auto_trans(item)
                local res = GetItemResource(converted and converted or item)

                if item and not res then
                    log('Unable to parse items')
                    return NilCommand:NilCommand()
                end

                -- Check if 'all' keyword is used with party/ally command (not allowed)
                if res and tostring(count):lower() == 'all' then
                    log('Cannot use "all" keyword with party/ally commands. All items would be traded to the first person.')
                    return NilCommand:NilCommand()
                end

                -- Resolve 'all' keyword to actual count (shouldn't reach here for party/ally, but keeping for safety)
                if res then
                    local resolved_count, error_msg = ResolveCount(count, res)
                    if resolved_count == nil then
                        log(error_msg or 'Unable to resolve count')
                        return NilCommand:NilCommand()
                    end
                    count = resolved_count
                end

                if count and not tonumber(count) then
                    log('Unable to parse items')
                    return NilCommand:NilCommand()
                end

                table.insert(items, { item = res, count = count })
            end

            -- Pass true for alliance, false for party
            return PartyCommand:PartyCommand(items, is_ally_command)
        end

        local target = nil
        if #args % 2 == 0 then
            local mob = windower.ffxi.get_mob_by_target('t')
            target = mob
        else
            local mob = windower.ffxi.get_mob_by_name((tostring(table.remove(args, #args)):gsub("^%l", string.upper)))
            target = mob
        end

        if not target or target.is_npc then
            log('Could not determine trade partner')
            return NilCommand:NilCommand()
        end

        local items = {}
        while #args > 0 do
            local count = table.remove(args, 1)
            local item = table.remove(args, 1)
            local converted = windower.convert_auto_trans(item)
            local res = GetItemResource(converted and converted or item)

            if item and not res then
                log('Unable to parse items')
                return NilCommand:NilCommand()
            end

            -- Resolve 'all' keyword to actual count
            if res then
                local resolved_count, error_msg = ResolveCount(count, res)
                if resolved_count == nil then
                    log(error_msg or 'Unable to resolve count')
                    return NilCommand:NilCommand()
                end
                count = resolved_count
            end

            if count and not tonumber(count) then
                log('Unable to parse items')
                return NilCommand:NilCommand()
            end

            table.insert(items, { item = res, count = count })
        end

        -- Check if we have a single item that exceeds the trade limit
        -- If so, use SequentialTradeCommand
        if #items == 1 then
            local item_data = items[1]
            local stack_size = tonumber(item_data.item.stack) and tonumber(item_data.item.stack) or 1
            local max_tradeable = CalculateMaxTradeable(item_data.item, stack_size)
            local item_count = tonumber(item_data.count)

            if item_count > max_tradeable then
                return SequentialTradeCommand:SequentialTradeCommand(target.id, item_data.item, item_count)
            end
        end

        return OfferCommand:OfferCommand(target.id, items)
    end

    return CommandFactory
end

--------------------------------------------------------------------------------
require('logger')
packets = require('util/packets')
settings = require('util/settings')
resources = require('resources')

local CommandFactory = require('command/factory')
local NilCommand = require('command/nil')

--------------------------------------------------------------------------------
local command = NilCommand:NilCommand()

--------------------------------------------------------------------------------
-- List support
--------------------------------------------------------------------------------
local queue = nil   -- { target = 'name', batches = { {item, 'all', item, 'all'}, ... } }
local LIST_DIR = windower.addon_path .. 'lists/'
local MAX_SLOTS = 8

local function ListFile(name)
    return LIST_DIR .. name:lower() .. '.txt'
end

local function ReadList(name)
    local f = io.open(ListFile(name), 'r')
    if not f then return nil end
    local items = {}
    for line in f:lines() do
        line = line:gsub('^%s+', ''):gsub('%s+$', '')
        if line ~= '' and line:sub(1, 1) ~= '#' then
            items[#items + 1] = line
        end
    end
    f:close()
    return items
end

-- True if the named trade target is this very character. Checks the name and
-- also whether the mob found under that name is this character (same id).
local function IsSelf(target)
    local t = tostring(target):lower()
    if t == 'party' or t == 'ally' then return false end
    local player = windower.ffxi.get_player()
    if not player then return false end
    if player.name:lower() == t then return true end
    local mob = windower.ffxi.get_mob_by_name((tostring(target):gsub('^%l', string.upper)))
    return mob ~= nil and mob.id == player.id
end

local function ShowLists()
    local files = windower.get_dir(LIST_DIR) or {}
    local names = {}
    for _, file in ipairs(files) do
        local n = file:match('^(.+)%.txt$')
        if n then names[#names + 1] = n end
    end
    if #names == 0 then
        log('No lists found in ' .. LIST_DIR)
    else
        table.sort(names)
        log('Lists: ' .. table.concat(names, ', '))
    end
end

-- Maps lowercase item name -> { name, slots = stacks used, count = total quantity }
-- (main inventory only, unequipped items only)
local function InventoryStacks()
    local stacks = {}
    local bag = windower.ffxi.get_items(0)
    if not bag then return stacks end
    for i = 1, bag.max do
        local entry = bag[i]
        if entry and entry.id and entry.id ~= 0 and entry.status == 0 then
            local res = resources.items[entry.id]
            if res then
                local key = res.en:lower()
                local s = stacks[key] or { name = res.en, slots = 0, count = 0, quantities = {} }
                s.slots = s.slots + 1
                s.count = s.count + (entry.count or 1)
                s.quantities[#s.quantities + 1] = entry.count or 1
                stacks[key] = s
            end
        end
    end
    return stacks
end

-- Wildcards: * matches any run of characters, ? matches one character.
-- Examples: "Shard of *", "Murky *", "Alabaster Part ?", "*Jadeite"
local function IsWildcard(s)
    return tostring(s):find('[%*%?]') ~= nil
end

local function WildcardToPattern(w)
    local p = tostring(w):lower():gsub('[%^%$%(%)%%%.%[%]%+%-]', '%%%0')   -- escape Lua magic chars
    p = p:gsub('%*', '.*'):gsub('%?', '.')
    return '^' .. p .. '$'
end

-- Inventory entries (from InventoryStacks) whose name matches the wildcard, sorted by name
local function MatchInventory(wild, stacks)
    stacks = stacks or InventoryStacks()
    local pat = WildcardToPattern(wild)
    local out = {}
    for key, s in pairs(stacks) do
        if key:match(pat) then out[#out + 1] = s end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- Each batch is a flat arg list: count, item, count, item, ...
-- List lines may be exact names or wildcards; each item is only added once.
local function BuildBatches(items)
    local stacks = InventoryStacks()

    local entries, seen = {}, {}
    for _, name in ipairs(items) do
        if IsWildcard(name) then
            for _, s in ipairs(MatchInventory(name, stacks)) do
                local k = s.name:lower()
                if not seen[k] then seen[k] = true; entries[#entries + 1] = s end
            end
        else
            local k = name:lower()
            local s = stacks[k]
            if s and not seen[k] then seen[k] = true; entries[#entries + 1] = s end
        end
    end

    local batches, current, used = {}, {}, 0
    for _, s in ipairs(entries) do
        if used + s.slots > MAX_SLOTS and used > 0 then
            batches[#batches + 1] = current
            current, used = {}, 0
        end
        current[#current + 1] = s.count
        current[#current + 1] = s.name
        used = used + s.slots
    end
    if used > 0 then batches[#batches + 1] = current end
    return batches, #entries
end

-- For plain trades: replace any wildcard item with the matching items in this
-- character's inventory. Return the expanded arguments and, if needed, batches.
local function ExpandWildcards(args)
    local npairs_ = #args - (#args % 2)   -- an odd count means the last arg is the target/party
    local out = {}
    local stacks
    for i = 1, npairs_, 2 do
        local count, item = args[i], tostring(args[i + 1])
        if IsWildcard(item) then
            stacks = stacks or InventoryStacks()
            local matches = MatchInventory(item, stacks)
            if #matches == 0 then
                return nil, 'No items match "' .. item .. '"'
            end
            for _, s in ipairs(matches) do
                out[#out + 1] = count
                out[#out + 1] = s.name
            end
        else
            out[#out + 1] = count
            out[#out + 1] = item
        end
    end
    local batches
    if stacks then
        local current, used, requested = {}, 0, {}
        batches = {}
        for i = 1, #out, 2 do
            local item = out[i + 1]
            local key = (windower.convert_auto_trans(item) or item):lower()
            local entry = stacks[key]
            local gil = key == 'gil'
            local available = gil and windower.ffxi.get_items().gil or (entry and entry.count)
            local count = tostring(out[i]):lower() == 'all' and available or tonumber(out[i])
            if not count or count <= 0 or count % 1 ~= 0 then
                return nil, 'Invalid quantity for ' .. item
            end
            if requested[key] then
                return nil, 'Item matched more than once: ' .. item
            end
            requested[key] = true
            if not available or count > available then
                return nil, 'Not enough items: ' .. item
            end
            local quantities = gil and {count} or entry.quantities
            table.sort(quantities, function(a, b) return a > b end)
            local stack_index = 1
            repeat
                local amount, slots = 0, 0
                while amount < count and (gil or used + slots < MAX_SLOTS) do
                    amount = math.min(count, amount + quantities[stack_index])
                    stack_index = stack_index + 1
                    slots = slots + 1
                end
                current[#current + 1] = amount
                current[#current + 1] = item
                used = used + (gil and 0 or slots)
                count = count - amount
                if used == MAX_SLOTS then
                    batches[#batches + 1] = current
                    current, used = {}, 0
                end
            until count == 0
        end
        if #current > 0 then batches[#batches + 1] = current end
        if #batches <= 1 then batches = nil end
    end
    for i = npairs_ + 1, #args do out[#out + 1] = args[i] end
    return out, nil, batches
end

local OnSuccess, OnFailure

-- Called whenever a list run ends (complete, failed, rejected). Used so the
-- multi-character coordinator knows when this character is done.
local on_finish = nil

local function Finish(status)
    local cb = on_finish
    on_finish = nil
    queue = nil
    if cb then cb(status) end
end

local function StartNextBatch()
    if not queue then return end
    if #queue.batches == 0 then
        log('Trade queue complete')
        Finish('complete')
        return
    end
    local batch = table.remove(queue.batches, 1)
    -- Factory expects: count, item, count, item, ..., target
    local args = {}
    for _, v in ipairs(batch) do args[#args + 1] = v end
    args[#args + 1] = queue.target
    command = CommandFactory.CreateCommand(unpack(args))
    if command:Type() == 'NilCommand' then
        -- factory already logged why (bad target, unparsed item, out of range, etc.)
        Finish('failed')
        return
    end
    command:SetSuccessCallback(OnSuccess)
    command:SetFailureCallback(OnFailure)
    if queue.wildcard then
        local offered = {}
        for i = 1, #batch, 2 do
            offered[#offered + 1] = tostring(batch[i]) .. ' x ' .. batch[i + 1]
        end
        log('Wildcard batch: ' .. table.concat(offered, ', '))
    end
    command()
end

local function ResetCommand()
    command = NilCommand:NilCommand()
    if queue then
        local pending = queue
        coroutine.schedule(function()
            if queue == pending then StartNextBatch() end
        end, 2)
    elseif on_finish then
        Finish('complete')                      -- plain (non-list) trade finished
    end
end

-- cb (optional) is called with a status string when this character is finished
local function StartList(listname, target, cb)
    local function bail(msg, status)
        log(msg)
        if cb then cb(status) end
    end

    if queue or command:Type() ~= 'NilCommand' then
        return bail('A trade is already running', 'busy')
    end
    local t = tostring(target):lower()
    if t == 'party' or t == 'ally' then
        return bail('Lists can only be traded to a single player, not party/ally', 'failed')
    end
    if IsSelf(target) then
        return bail('Skipping: this character is the trade target', 'self')
    end
    local items = ReadList(listname)
    if not items then
        return bail('List not found: ' .. listname, 'list not found')
    end
    local batches, found = BuildBatches(items)
    if #batches == 0 then
        return bail('None of the items in "' .. listname .. '" are in your inventory', 'nothing to trade')
    end
    log(('Trading %d item type(s) from "%s" in %d trade(s)'):format(found, listname, #batches))
    queue = { target = target, batches = batches }
    on_finish = cb
    StartNextBatch()
end

local function StartWildcardBatches(args, batches, cb)
    local target = #args % 2 == 1 and args[#args] or nil
    if not target then
        local mob = windower.ffxi.get_mob_by_target('t')
        target = mob and not mob.is_npc and mob.name
    end
    if not target or IsSelf(target) or tostring(target):lower() == 'party' or tostring(target):lower() == 'ally' then
        log('Multiple wildcard trades require a single player target')
        if cb then cb('failed') end
        return
    end
    log(('Trading wildcard matches in %d trades'):format(#batches))
    queue = {target = target, batches = batches, wildcard = true}
    on_finish = cb
    StartNextBatch()
end

-- Plain (non-list) trade for one character. args = count, item, ..., target
-- cb (optional) is called with a status string when this character is finished
local function StartTrade(args, cb)
    local function bail(msg, status)
        log(msg)
        if cb then cb(status) end
    end

    if queue or command:Type() ~= 'NilCommand' then
        return bail('A trade is already running', 'busy')
    end

    if IsSelf(args[#args]) then
        return bail('Skipping: this character is the trade target', 'self')
    end

    -- expand wildcards against this character's own inventory
    local expanded, err, batches = ExpandWildcards(args)
    if not expanded then return bail(err, 'nothing to trade') end
    if batches then return StartWildcardBatches(expanded, batches, cb) end
    args = expanded

    -- skip characters that don't carry every requested item
    local stacks = InventoryStacks()
    for i = 2, #args - 1, 2 do
        local name = tostring(args[i])
        local converted = windower.convert_auto_trans(name)
        if not stacks[(converted or name):lower()] then
            return bail('Missing item: ' .. name, 'nothing to trade')
        end
    end

    command = CommandFactory.CreateCommand(unpack(args))
    if command:Type() == 'NilCommand' then
        -- factory already logged why
        if cb then cb('failed') end
        return
    end
    on_finish = cb
    command:SetSuccessCallback(OnSuccess)
    command:SetFailureCallback(OnFailure)
    command()
end

--------------------------------------------------------------------------------
-- Multi-character coordination (all loaded characters take turns)
--------------------------------------------------------------------------------
-- One character runs //tp everyone <normal trade or list command> (or //tp @all ...).
-- It asks every other loaded character to report in (via IPC), then gives each one
-- a turn, waiting for "done" before starting the next. The target is never included.
--   //tp everyone|@all list <listname> <target>
--   //tp everyone|@all <count|all> <item> [<count|all> <item> ...] <target>
--------------------------------------------------------------------------------
local function IsMultiKeyword(s)
    local k = tostring(s or ''):lower()
    return k == 'everyone' or k == '@all'
end

local TURN_TIMEOUT = 180   -- seconds to wait for one character before skipping it
local coord = nil          -- { kind, args, order = {names}, idx, token, collecting }

local function RunKind(kind, args, cb)
    if kind == 'list' then
        StartList(args[1], args[2], cb)
    else
        StartTrade(args, cb)
    end
end

local function MyName()
    local p = windower.ffxi.get_player()
    return p and p.name
end

local function Send(...)
    windower.send_ipc_message('tp|' .. table.concat({...}, '|'))
end

local NextTurn

local function TurnDone(name, status)
    if not coord or coord.collecting then return end
    if coord.order[coord.idx] ~= name then return end   -- stale/unexpected
    log(name .. ': ' .. tostring(status))
    coord.token = coord.token + 1                        -- cancels this turn's timeout
    -- full pause only after a real trade; skip almost instantly if nothing was traded
    local skipped = { ['nothing to trade'] = true, ['self'] = true, ['list not found'] = true,
                      ['busy'] = true, ['failed'] = true }
    coroutine.schedule(NextTurn, skipped[status] and 0.1 or 2)
end

NextTurn = function()
    if not coord then return end
    coord.idx = coord.idx + 1
    local name = coord.order[coord.idx]
    if not name then
        log('All characters finished')
        coord = nil
        return
    end

    coord.token = coord.token + 1
    local token = coord.token
    log('Turn: ' .. name)

    local me = MyName()
    if me and name:lower() == me:lower() then
        RunKind(coord.kind, coord.args, function(status) TurnDone(name, status) end)
    else
        Send('turn', name, coord.kind, unpack(coord.args))
    end

    coroutine.schedule(function()
        if coord and coord.token == token then
            log(name .. ' timed out, skipping')
            NextTurn()
        end
    end, TURN_TIMEOUT)
end

-- kind = 'list' (args = {listname, target}) or 'trade' (args = count,item,...,target)
local function StartAll(kind, args)
    if coord then log('Already coordinating a trade (//tp stop to cancel)') return end
    local me = MyName()
    if not me then log('Not logged in') return end
    local target = args[#args]
    local t = tostring(target):lower()
    if t == 'party' or t == 'ally' then
        log('//tp everyone|@all needs a single player as the target, not party/ally')
        return
    end
    if kind == 'list' and not ReadList(args[1]) then
        log('List not found: ' .. tostring(args[1]))
        return
    end

    coord = { kind = kind, args = args, order = {}, idx = 0, token = 0, collecting = true }
    if not IsSelf(target) then
        coord.order[1] = me   -- this character takes part too, unless it is the target
    end
    log('Looking for other characters...')
    Send('roster', me, target)

    coroutine.schedule(function()
        if not coord then return end
        coord.collecting = false
        table.sort(coord.order)
        if #coord.order == 0 then
            log('No characters found to trade')
            coord = nil
            return
        end
        log('Order: ' .. table.concat(coord.order, ', '))
        NextTurn()
    end, 2)
end

local function OnIPC(msg)
    local parts = {}
    for p in (tostring(msg) .. '|'):gmatch('(.-)|') do parts[#parts + 1] = p end
    if parts[1] ~= 'tp' then return end

    local me = MyName()
    if not me then return end
    local cmd = parts[2]

    if cmd == 'roster' then
        -- parts: roster | initiator | target
        if not IsSelf(parts[4]) then
            Send('here', parts[3], me)
        end
    elseif cmd == 'here' then
        -- parts: here | initiator | name
        if coord and coord.collecting and parts[3] == me then
            table.insert(coord.order, parts[4])
        end
    elseif cmd == 'turn' then
        -- parts: turn | name | kind | args...
        if parts[3] == me then
            local args = {}
            for i = 5, #parts do args[#args + 1] = parts[i] end
            RunKind(parts[4], args, function(status) Send('done', me, status) end)
        end
    elseif cmd == 'done' then
        -- parts: done | name | status
        TurnDone(parts[3], parts[4])
    elseif cmd == 'stop' then
        queue = nil
        on_finish = nil
    end
end

--------------------------------------------------------------------------------
OnSuccess = function()
    if command:Type() == 'SequentialTradeCommand' then
        -- If all trades are complete, don't log "Accepted" again, just reset
        if command._all_trades_complete then
            ResetCommand()
            return
        end
        -- Otherwise, log "Accepted" for this individual trade and keep going
        log('Accepted')
        return
    end

    log('Accepted')
    if command:Type() ~= 'PartyCommand' then
        ResetCommand()
    elseif command._all_trades_complete then
        -- All party trades completed, reset the command
        ResetCommand()
    end
end

--------------------------------------------------------------------------------
OnFailure = function()
    log('Rejected')
    local was_list = (queue ~= nil) or (on_finish ~= nil)
    if command:Type() ~= 'PartyCommand' then
        command = NilCommand:NilCommand()
    elseif command._all_trades_complete then
        -- All party trades completed, reset the command
        command = NilCommand:NilCommand()
    end
    -- stop the rest of a list if a trade fails, and tell the coordinator
    if was_list then Finish('rejected') end
end

--------------------------------------------------------------------------------
local function OnLoad()
    settings.load()
    if windower.create_dir then windower.create_dir(LIST_DIR) end
end

--------------------------------------------------------------------------------
local function OnCommand(...)
    local args = {...}

    -- Handle timeout command
    if #args >= 2 and tostring(args[1]):lower() == 'timeout' then
        local timeout_value = tonumber(args[2])
        if timeout_value and timeout_value > 0 then
            settings.config.timeout = timeout_value
            settings.save()
            log('Timeout set to ' .. timeout_value .. ' seconds')
        else
            log('Invalid timeout value. Must be a positive number.')
        end
        return
    end

    -- List commands
    local first = args[1] and tostring(args[1]):lower()
    if first == 'lists' then
        ShowLists()
        return
    elseif IsMultiKeyword(first) then
        if args[2] and tostring(args[2]):lower() == 'list' then
            -- //tp everyone|@all list <listname> <target>
            if #args >= 4 then
                StartAll('list', { tostring(args[3]), tostring(args[4]) })
            else
                log('Usage: //tp everyone|@all list <listname> <target>')
            end
        elseif #args >= 4 and (#args - 1) % 2 == 1 then
            -- //tp everyone|@all <count|all> <item> [...] <target>
            local rest = {}
            for i = 2, #args do rest[#rest + 1] = tostring(args[i]) end
            StartAll('trade', rest)
        else
            log('Usage: //tp everyone|@all list <listname> <target>')
            log('   or: //tp everyone|@all <count|all> <item> ... <target>')
        end
        return
    elseif first == 'stop' then
        coord = nil
        queue = nil
        on_finish = nil
        Send('stop')
        log('Stopped (a trade already in progress will finish)')
        return
    elseif first == 'list' then
        if #args >= 3 and tostring(args[2]):lower() == 'show' then
            local items = ReadList(tostring(args[3]))
            if items then
                log(args[3] .. ': ' .. table.concat(items, ', '))
            else
                log('List not found: ' .. tostring(args[3]))
            end
        elseif #args >= 3 then
            if command:Type() ~= 'NilCommand' then
                log('Already running a complex command')
            else
                StartList(tostring(args[2]), args[3])
            end
        else
            log('Usage: //tp list <listname> <target>  |  //tp list show <listname>  |  //tp lists')
        end
        return
    end

    if not queue and command:Type() == 'NilCommand' then
        local given = {...}
        if #given % 2 == 1 and IsSelf(given[#given]) then
            log('You are the trade target')
            return
        end
        local expanded, err, batches = ExpandWildcards(given)
        if not expanded then
            log(err)
            return
        end
        if batches then return StartWildcardBatches(expanded, batches) end
        command = CommandFactory.CreateCommand(unpack(expanded))
        command:SetSuccessCallback(OnSuccess)
        command:SetFailureCallback(OnFailure)
        command()
    else
        log('Already running a complex command')
    end
end

--------------------------------------------------------------------------------
local function OnIncomingData(id, _, pkt, b, i)
    if not packets.is_duplicate(id, pkt) then
        return command:OnIncomingData(id, pkt)
    else
        return false
    end
end

--------------------------------------------------------------------------------
local function OnOutgoingData(id, _, pkt, b, i)
    return command:OnOutgoingData(id, pkt)
end

--------------------------------------------------------------------------------
windower.register_event('load', OnLoad)
windower.register_event('addon command', OnCommand)
windower.register_event('incoming chunk', OnIncomingData)
windower.register_event('outgoing chunk', OnOutgoingData)
windower.register_event('ipc message', OnIPC)
