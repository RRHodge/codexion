/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   dongle_wait.c                                      :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: rarabeto <rarabeto@student.42antananarivo  +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/12/05 20:11:19 by rarabeto          #+#    #+#             */
/*   Updated: 2026/12/09 12:00:00 by rarabeto         ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "codexion.h"

static int	can_bypass(t_coder *c, t_dongle *d, t_node *top, long now)
{
	t_coder		*other;
	t_dongle	*blocked;
	long		finish;

	if (c->sim->params.scheduler != POLICY_EDF)
		return (0);
	other = &c->sim->coders[top->id - 1];
	pthread_mutex_lock(&other->mutex);
	blocked = other->blocked_on;
	pthread_mutex_unlock(&other->mutex);
	if (!blocked || blocked == d)
		return (0);
	finish = now + c->sim->params.time_to_compile
		+ c->sim->params.dongle_cooldown;
	return (finish < top->key);
}

static int	dongle_is_ready(t_coder *c, t_dongle *d, long now)
{
	t_node	*top;

	if (d->taken || now < d->available_at)
		return (0);
	top = heap_top(&d->queue);
	if (!top || top->id == c->id)
		return (1);
	return (can_bypass(c, d, top, now));
}

static int	claim_both(t_coder *c)
{
	heap_remove(&c->first->queue, c->id);
	heap_remove(&c->second->queue, c->id);
	pthread_mutex_lock(&c->mutex);
	c->last_compile_start = get_time_ms();
	pthread_mutex_unlock(&c->mutex);
	c->first->taken = 1;
	c->second->taken = 1;
	pthread_mutex_unlock(&c->second->mutex);
	pthread_mutex_unlock(&c->first->mutex);
	return (1);
}

static int	take_single_dongle(t_coder *c, long key)
{
	long	now;

	pthread_mutex_lock(&c->first->mutex);
	if (!heap_push(&c->first->queue, key, c->id))
	{
		pthread_mutex_unlock(&c->first->mutex);
		return (0);
	}
	while (!is_stopped(c->sim))
	{
		now = get_time_ms();
		if (dongle_is_ready(c, c->first, now))
		{
			heap_remove(&c->first->queue, c->id);
			pthread_mutex_lock(&c->mutex);
			c->last_compile_start = now;
			pthread_mutex_unlock(&c->mutex);
			c->first->taken = 1;
			pthread_mutex_unlock(&c->first->mutex);
			return (1);
		}
		wait_on_dongle(c, c->first);
		pthread_mutex_lock(&c->first->mutex);
	}
	heap_remove(&c->first->queue, c->id);
	pthread_mutex_unlock(&c->first->mutex);
	return (0);
}

int	dongles_take(t_coder *c, long key)
{
	long	now;

	if (c->first == c->second)
		return (take_single_dongle(c, key));
	if (!push_requests(c, key))
		return (0);
	while (!is_stopped(c->sim))
	{
		pthread_mutex_lock(&c->first->mutex);
		pthread_mutex_lock(&c->second->mutex);
		now = get_time_ms();
		if (dongle_is_ready(c, c->first, now)
			&& dongle_is_ready(c, c->second, now))
			return (claim_both(c));
		if (!dongle_is_ready(c, c->first, now))
		{
			pthread_mutex_unlock(&c->second->mutex);
			wait_on_dongle(c, c->first);
		}
		else
		{
			pthread_mutex_unlock(&c->first->mutex);
			wait_on_dongle(c, c->second);
		}
	}
	cleanup_requests(c);
	return (0);
}
