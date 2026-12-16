/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   dongle.c                                           :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: rarabeto <rarabeto@student.42antananarivo  +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/12/05 20:11:08 by rarabeto          #+#    #+#             */
/*   Updated: 2026/12/09 12:00:00 by rarabeto         ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "codexion.h"

int	dongle_init(t_dongle *d)
{
	if (pthread_mutex_init(&d->mutex, NULL) != 0)
		return (0);
	if (pthread_cond_init(&d->cond, NULL) != 0)
	{
		pthread_mutex_destroy(&d->mutex);
		return (0);
	}
	if (!heap_init(&d->queue, 2))
	{
		pthread_cond_destroy(&d->cond);
		pthread_mutex_destroy(&d->mutex);
		return (0);
	}
	d->taken = 0;
	d->available_at = 0;
	return (1);
}

void	dongle_destroy(t_dongle *d)
{
	heap_destroy(&d->queue);
	pthread_cond_destroy(&d->cond);
	pthread_mutex_destroy(&d->mutex);
}

void	set_blocked(t_coder *c, t_dongle *d)
{
	pthread_mutex_lock(&c->mutex);
	c->blocked_on = d;
	pthread_mutex_unlock(&c->mutex);
}

void	wait_on_dongle(t_coder *c, t_dongle *d)
{
	struct timespec	ts;
	long			now;

	if (is_stopped(c->sim))
	{
		pthread_mutex_unlock(&d->mutex);
		return ;
	}
	set_blocked(c, d);
	now = get_time_ms();
	if (!d->taken && now < d->available_at)
	{
		ms_to_timespec(d->available_at, &ts);
		pthread_cond_timedwait(&d->cond, &d->mutex, &ts);
	}
	else if (!is_stopped(c->sim))
		pthread_cond_wait(&d->cond, &d->mutex);
	set_blocked(c, NULL);
	pthread_mutex_unlock(&d->mutex);
}

void	dongle_release(t_sim *sim, t_dongle *d)
{
	pthread_mutex_lock(&d->mutex);
	d->taken = 0;
	d->available_at = get_time_ms() + sim->params.dongle_cooldown;
	pthread_cond_broadcast(&d->cond);
	pthread_mutex_unlock(&d->mutex);
}
