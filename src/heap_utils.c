/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   heap_utils.c                                       :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: rarabeto <rarabeto@student.42antananarivo  +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/12/05 20:15:03 by rarabeto          #+#    #+#             */
/*   Updated: 2026/12/09 12:00:00 by rarabeto         ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "codexion.h"

int	node_less(t_node *a, t_node *b)
{
	if (a->key != b->key)
		return (a->key < b->key);
	return (a->id < b->id);
}

void	node_swap(t_node *a, t_node *b)
{
	t_node	tmp;

	tmp = *a;
	*a = *b;
	*b = tmp;
}

void	sift_up(t_heap *h, int i)
{
	int	parent;

	while (i > 0)
	{
		parent = (i - 1) / 2;
		if (!node_less(&h->data[i], &h->data[parent]))
			break ;
		node_swap(&h->data[i], &h->data[parent]);
		i = parent;
	}
}

void	sift_down(t_heap *h, int i)
{
	int	small;
	int	l;
	int	r;

	while (1)
	{
		l = 2 * i + 1;
		r = l + 1;
		small = i;
		if (l < h->size && node_less(&h->data[l], &h->data[small]))
			small = l;
		if (r < h->size && node_less(&h->data[r], &h->data[small]))
			small = r;
		if (small == i)
			break ;
		node_swap(&h->data[i], &h->data[small]);
		i = small;
	}
}

int	heap_remove(t_heap *h, int id)
{
	int	i;

	i = 0;
	while (i < h->size)
	{
		if (h->data[i].id == id)
		{
			h->size--;
			if (i < h->size)
			{
				h->data[i] = h->data[h->size];
				sift_up(h, i);
				sift_down(h, i);
			}
			return (1);
		}
		i++;
	}
	return (0);
}
