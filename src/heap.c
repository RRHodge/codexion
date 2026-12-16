/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   heap.c                                             :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: rarabeto <rarabeto@student.42antananarivo  +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/12/05 20:12:08 by rarabeto          #+#    #+#             */
/*   Updated: 2026/12/09 12:00:00 by rarabeto         ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "codexion.h"

int	heap_init(t_heap *h, int cap)
{
	h->data = malloc(sizeof(t_node) * cap);
	if (!h->data)
		return (0);
	h->size = 0;
	h->cap = cap;
	return (1);
}

void	heap_destroy(t_heap *h)
{
	free(h->data);
	h->data = NULL;
	h->size = 0;
	h->cap = 0;
}

int	heap_push(t_heap *h, long key, int id)
{
	if (h->size >= h->cap)
		return (0);
	h->data[h->size].key = key;
	h->data[h->size].id = id;
	h->size++;
	sift_up(h, h->size - 1);
	return (1);
}

int	heap_pop(t_heap *h, t_node *out)
{
	if (h->size == 0)
		return (0);
	*out = h->data[0];
	h->size--;
	h->data[0] = h->data[h->size];
	sift_down(h, 0);
	return (1);
}

t_node	*heap_top(t_heap *h)
{
	if (h->size == 0)
		return (NULL);
	return (&h->data[0]);
}
