/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   dongle_queue.c                                     :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: rarabeto <rarabeto@student.42antananarivo  +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/12/09 12:00:00 by rarabeto          #+#    #+#             */
/*   Updated: 2026/12/09 12:00:00 by rarabeto         ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "codexion.h"

int	push_requests(t_coder *c, long key)
{
	pthread_mutex_lock(&c->first->mutex);
	pthread_mutex_lock(&c->second->mutex);
	if (!heap_push(&c->first->queue, key, c->id))
	{
		pthread_mutex_unlock(&c->second->mutex);
		pthread_mutex_unlock(&c->first->mutex);
		return (0);
	}
	if (!heap_push(&c->second->queue, key, c->id))
	{
		heap_remove(&c->first->queue, c->id);
		pthread_mutex_unlock(&c->second->mutex);
		pthread_mutex_unlock(&c->first->mutex);
		return (0);
	}
	pthread_mutex_unlock(&c->second->mutex);
	pthread_mutex_unlock(&c->first->mutex);
	return (1);
}

void	cleanup_requests(t_coder *c)
{
	pthread_mutex_lock(&c->first->mutex);
	pthread_mutex_lock(&c->second->mutex);
	heap_remove(&c->first->queue, c->id);
	heap_remove(&c->second->queue, c->id);
	pthread_mutex_unlock(&c->second->mutex);
	pthread_mutex_unlock(&c->first->mutex);
	set_blocked(c, NULL);
}
