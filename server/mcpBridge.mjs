const DEFAULT_MCP_ROOMS_URL = (process.env.MCP_ROOMS_URL || 'https://leonid-mcp.duckdns.org').replace(/\/+$/, '');

export async function fetchMcpListingOrRoom({ roomId, listingId }) {
  const baseUrl = DEFAULT_MCP_ROOMS_URL;

  if (roomId) {
    const res = await fetch(`${baseUrl}/api/rooms/${encodeURIComponent(roomId)}`, {
      signal: AbortSignal.timeout(8000),
    });
    if (!res.ok) {
      throw new Error(`mcp-rooms room ${roomId} returned HTTP ${res.status}`);
    }
    const room = await res.json();
    let linkedListing = null;
    if (room.listingId) {
      const lRes = await fetch(`${baseUrl}/api/listings/${encodeURIComponent(room.listingId)}`, {
        signal: AbortSignal.timeout(8000),
      }).catch(() => null);
      if (lRes && lRes.ok) {
        linkedListing = await lRes.json();
      }
    }
    const priceMinor = linkedListing?.content?.price_minor;
    const priceRub = priceMinor ? Math.round(priceMinor / 100) : 0;
    return {
      source: 'mcp-rooms',
      mcpRoomId: room.id || roomId,
      mcpListingId: room.listingId || listingId || null,
      title: room.listingTitle || linkedListing?.content?.title || `Сделка из комнаты ${roomId}`,
      valueA: linkedListing?.content?.description || room.listingTitle || 'Условия из переговорной комнаты mcp-rooms',
      valueB: priceRub > 0 ? `${priceRub} ₽` : 'По договорённости / бартер',
      currency: priceRub > 0 ? 'RUB' : 'BARTER',
      amount: priceRub,
      exchangeType: priceRub > 0 ? 'GOODS' : 'BARTER',
      deadlineDays: 7,
      description: `Импортировано из mcp-rooms (${room.id || roomId}). Участников: ${(room.participants || []).length}.`,
    };
  }

  if (listingId) {
    const res = await fetch(`${baseUrl}/api/listings/${encodeURIComponent(listingId)}`, {
      signal: AbortSignal.timeout(8000),
    });
    if (!res.ok) {
      throw new Error(`mcp-rooms listing ${listingId} returned HTTP ${res.status}`);
    }
    const listing = await res.json();
    const content = listing.content || {};
    const priceRub = content.price_minor ? Math.round(content.price_minor / 100) : 0;
    return {
      source: 'mcp-rooms',
      mcpRoomId: null,
      mcpListingId: listing.id || listingId,
      title: content.title || 'Сделка из ленты mcp-rooms',
      valueA: content.title || 'Предложение из объявления',
      valueB: priceRub > 0 ? `${priceRub} ₽` : 'По договорённости / бартер',
      currency: priceRub > 0 ? 'RUB' : 'BARTER',
      amount: priceRub,
      exchangeType: content.category === 'services' ? 'SERVICE' : priceRub > 0 ? 'GOODS' : 'BARTER',
      deadlineDays: 7,
      description: content.description || 'Импортировано из объявления mcp-rooms.',
    };
  }

  throw new Error('Требуется roomId или listingId из mcp-rooms');
}

export async function fetchPublicMcpFeed(limit = 20) {
  const baseUrl = DEFAULT_MCP_ROOMS_URL;
  const res = await fetch(`${baseUrl}/api/listings`, {
    signal: AbortSignal.timeout(8000),
  });
  if (!res.ok) {
    throw new Error(`mcp-rooms listings returned HTTP ${res.status}`);
  }
  const list = await res.json();
  if (!Array.isArray(list)) return [];
  return list.slice(0, limit).map((item) => {
    const content = item.content || {};
    const priceRub = content.price_minor ? Math.round(content.price_minor / 100) : 0;
    return {
      id: item.id,
      title: content.title || 'Без названия',
      description: content.description || '',
      category: content.category || 'other',
      kind: content.kind || 'offer',
      locality: content.locality || 'Онлайн',
      priceRubles: priceRub,
      authorName: item.author_name || item.owner || 'Участник',
      modes: content.modes || [],
    };
  });
}
